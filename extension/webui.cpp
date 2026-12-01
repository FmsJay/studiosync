// StudioSync's web UI server (extension/webui.h has the why). One thread accepts on 127.0.0.1; the direct link's listener hands over HTTP
// connections that reach it on the Tailscale address; each connection gets a short-lived thread of its own (at most MAX_CLIENTS: an open
// event stream holds one). One request per connection, then closed, except the event stream. Nothing here touches REAPER's API: the
// ReaScript functions at the end only copy under a lock. Only files under the pages' folder, and the files Lua offers by name
// (StudioSync_WebUIOffer: the latest mix of each song, lib/phonerec.lua), are ever read; nothing is ever run.
// GPL-3.0-or-later.
#ifdef _WIN32
#define NOMINMAX
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
typedef SOCKET sock_t;
#define BAD_SOCK INVALID_SOCKET
#define close_sock closesocket
#define SEND_FLAGS 0
#else
#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>
typedef int sock_t;
#define BAD_SOCK (-1)
#define close_sock close
#ifdef MSG_NOSIGNAL
#define SEND_FLAGS MSG_NOSIGNAL // (a browser gone mid-answer would raise SIGPIPE, which ends REAPER)
#else
#define SEND_FLAGS 0
#endif
#endif
#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <mutex>
#include <random>
#include <set>
#include <thread>
#include "direct.h"
#include "webui.h"
#include "pace.h"

// ---- the pure parts ---------------------------------------------------------------------------------------------------------------------
static std::string lower(std::string s) { for (char &c : s) if (c >= 'A' && c <= 'Z') c = (char)(c - 'A' + 'a'); return s; }
static std::string trim(const std::string &s)
{
  size_t a = 0, b = s.size();
  while (a < b && (s[a] == ' ' || s[a] == '\t')) ++a;
  while (b > a && (s[b - 1] == ' ' || s[b - 1] == '\t')) --b;
  return s.substr(a, b - a);
}

bool webui_parse_head(const std::string &head, WebReq &out)
{
  out = WebReq();
  size_t e = head.find("\r\n");
  if (e == std::string::npos) return false;
  const std::string line = head.substr(0, e);
  const size_t s1 = line.find(' '), s2 = s1 == std::string::npos ? s1 : line.find(' ', s1 + 1);
  if (s2 == std::string::npos || line.find(' ', s2 + 1) != std::string::npos) return false;
  out.method = line.substr(0, s1);
  const std::string target = line.substr(s1 + 1, s2 - s1 - 1), ver = line.substr(s2 + 1);
  if (out.method.empty() || out.method.size() > 8 || (ver != "HTTP/1.1" && ver != "HTTP/1.0")) return false;
  for (char c : out.method) if (c < 'A' || c > 'Z') return false;
  if (target.empty() || target[0] != '/' || target.size() > 2048) return false;
  for (unsigned char c : target) if (c <= ' ' || c >= 127) return false;
  const size_t q = target.find('?');
  out.path = target.substr(0, q);
  if (q != std::string::npos) out.query = target.substr(q + 1);
  for (size_t at = e + 2; at < head.size();) {
    const size_t n = head.find("\r\n", at);
    if (n == std::string::npos) return false;
    if (n == at) break; // the blank line
    const std::string h = head.substr(at, n - at);
    const size_t colon = h.find(':');
    if (colon == std::string::npos || colon == 0) return false;
    out.headers[lower(trim(h.substr(0, colon)))] = trim(h.substr(colon + 1));
    at = n + 2;
  }
  return true;
}

bool webui_file_for(const std::string &path, std::string &rel, std::string &ctype)
{
  rel = path == "/" ? "index.html" : path.substr(path.empty() ? 0 : 1);
  if (rel.empty() || rel.size() > 200) return false;
  for (char c : rel) if (!(isalnum((unsigned char)c) || c == '.' || c == '-' || c == '_' || c == '/')) return false;
  static const char *dev[] = { "con", "prn", "aux", "nul", "com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
                               "lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9" };
  for (size_t at = 0; at <= rel.size();) {
    size_t n = rel.find('/', at);
    if (n == std::string::npos) n = rel.size();
    const std::string seg = rel.substr(at, n - at);
    if (seg.empty() || seg[0] == '.') return false; // (no "..", no hidden files, no "//" or a trailing "/")
    const std::string base = lower(seg.substr(0, seg.find('.')));
    for (const char *d : dev) if (base == d) return false; // (Windows opens a device for these, whatever the folder)
    at = n + 1;
  }
  const size_t dot = rel.rfind('.');
  const std::string ext = dot == std::string::npos || rel.find('/', dot) != std::string::npos ? "" : lower(rel.substr(dot + 1));
  static const struct { const char *ext, *type; } types[] = {
    { "html", "text/html; charset=utf-8" }, { "css", "text/css; charset=utf-8" }, { "js", "text/javascript; charset=utf-8" },
    { "json", "application/json" }, { "svg", "image/svg+xml" }, { "png", "image/png" }, { "ico", "image/x-icon" },
    { "webmanifest", "application/manifest+json" }, { "txt", "text/plain; charset=utf-8" } };
  for (const auto &t : types) if (ext == t.ext) { ctype = t.type; return true; }
  return false;
}

std::string webui_token(const std::string &secret)
{
  if (secret.empty()) return "";
  static const char label[] = "StudioSync web UI v1";
  unsigned char mac[32];
  direct_hmac_sha256((const unsigned char *)secret.data(), secret.size(), (const unsigned char *)label, sizeof(label) - 1, mac);
  std::string out;
  char b[3];
  for (int i = 0; i < 16; ++i) { snprintf(b, sizeof(b), "%02x", mac[i]); out += b; }
  return out;
}

std::string webui_param(const std::string &query, const std::string &name)
{
  for (size_t at = 0; at <= query.size();) {
    size_t n = query.find('&', at);
    if (n == std::string::npos) n = query.size();
    const std::string kv = query.substr(at, n - at);
    const size_t eq = kv.find('=');
    if (eq != std::string::npos && kv.compare(0, eq, name) == 0 && eq == name.size()) return kv.substr(eq + 1);
    at = n + 1;
  }
  return "";
}

std::string webui_cookie(const std::string &header, const std::string &name)
{
  for (size_t at = 0; at < header.size();) {
    size_t n = header.find(';', at);
    if (n == std::string::npos) n = header.size();
    const std::string kv = trim(header.substr(at, n - at));
    const size_t eq = kv.find('=');
    if (eq != std::string::npos && kv.substr(0, eq) == name) return kv.substr(eq + 1);
    at = n + 1;
  }
  return "";
}

static bool same_text(const std::string &a, const std::string &b) // (constant time for equal lengths: the token's length is no secret)
{
  if (a.size() != b.size() || a.empty()) return false;
  unsigned char d = 0;
  for (size_t i = 0; i < a.size(); ++i) d |= (unsigned char)(a[i] ^ b[i]);
  return d == 0;
}
static std::string header(const WebReq &r, const char *name) { auto it = r.headers.find(name); return it == r.headers.end() ? "" : it->second; }

// (a proxy on this computer: `tailscale serve` giving the pages an https:// address, which a phone's browser wants before a page may use
// the microphone (lib/phonerec.lua). What it hands over came from the tailnet, so it needs the token as the link's port does)
static bool proxied_req(const WebReq &r)
{
  return !header(r, "x-forwarded-host").empty() || !header(r, "x-forwarded-for").empty() || !header(r, "x-forwarded-proto").empty();
}
int webui_auth(const WebReq &r, bool local, const std::string &token, int port, bool &set_cookie)
{
  set_cookie = false;
  const std::string host = header(r, "host"), origin = header(r, "origin");
  const std::string fwd_host = header(r, "x-forwarded-host");
  const bool proxied = proxied_req(r);
  if (r.method == "POST" && header(r, "x-studiosync") != "1") return 403;
  if (!origin.empty() && origin != "http://" + host && origin != "https://" + host && !(proxied && origin == "https://" + fwd_host))
    return 403; // (a page from anywhere else, asking with the visitor's cookie)
  if (local && !proxied) {
    char a[48], b[48];
    snprintf(a, sizeof(a), "127.0.0.1:%d", port);
    snprintf(b, sizeof(b), "localhost:%d", port);
    return host == a || host == b ? 0 : 403;
  }
  if (token.empty()) return 403;
  const std::string t = webui_param(r.query, "t");
  if (!t.empty()) {
    if (!same_text(t, token)) return 403;
    set_cookie = r.method == "GET";
    return 0;
  }
  return same_text(webui_cookie(header(r, "cookie"), "ss_webui"), token) ? 0 : 403;
}

// ---- browser guests: who gets in (webui.h; lib/guestweb.lua) ------------------------------------------------------------------------------
// Only these: the guest's page and the shared files it loads, and its own API under /api/guest/ (event stream, live socket, upload, action).
// Never /api/state or /api/events (every topic), /api/action, /api/upload, /api/file, /api/mix, /api/time or any other page.
bool webui_guest_path(const std::string &method, const std::string &path, bool pub)
{
  if (method == "POST") return path == "/api/guest/action" || path == "/api/guest/upload" || (pub && path == "/api/guest/redeem");
  static const char *files[] = { "/guest.html", "/guest.js", "/guest.css", "/guestworklet.js", "/style.css", "/phonefile.js", "/api/guest/events", "/api/guest/live" };
  for (const char *f : files) if (path == f) return method == "GET";
  return false;
}
int webui_guest_auth(const WebReq &r, std::map<std::string, WebGuest> &guests, double now, const std::string &fresh, std::string &gid, bool pub)
{
  gid.clear();
  const std::string host = header(r, "host"), origin = header(r, "origin"), fwd_host = header(r, "x-forwarded-host");
  if (r.method == "POST" && header(r, "x-studiosync") != "1") return 403;
  if (!origin.empty() && origin != "http://" + host && origin != "https://" + host && !(proxied_req(r) && origin == "https://" + fwd_host)) return 403;
  if (!webui_guest_path(r.method, r.path, pub)) return 403;
  const std::string ck = webui_cookie(header(r, "cookie"), pub ? "ss_pguest" : "ss_guest");
  for (auto &g : guests)
    if (g.second.pub == pub && !g.second.session.empty() && now < g.second.until && same_text(ck, g.second.session)) { gid = g.first; return 0; }
  const std::string code = webui_param(r.query, "g");
  if (pub && r.method == "GET" && r.path != "/guest.html" && r.path.compare(0, 5, "/api/") != 0) return 200; // (the page's script and style: nothing of anyone's in them)
  const bool peek = pub && r.method == "GET" && r.path == "/guest.html"; // (a public link opened, or a chat app's preview of it: shown, never used up)
  if (code.empty() || fresh.size() < 32 || !(peek || (pub ? r.method == "POST" && r.path == "/api/guest/redeem" : r.method == "GET" && r.path == "/guest.html"))) return 403;
  for (auto &g : guests) {
    WebGuest &w = g.second;
    if (w.pub != pub || w.code.empty() || now >= w.code_until || now >= w.until || !same_text(code, w.code)) continue;
    if (peek) { gid = g.first; return 200; }
    w.code.clear(); // (single use: the first browser gets it)
    w.session = fresh;
    gid = g.first;
    return 303;
  }
  return 403;
}

// One JSON object and nothing after it: the first '{' closes at the last byte (strings and escapes skipped). A guest's action is wrapped as
// {"topic":"guestweb","gid":...,"a":<it>}, so `{"x":1},"gid":"another guest's"` (closing early and adding keys of its own) must not pass.
static bool json_one_object(const std::string &s)
{
  if (s.empty() || s[0] != '{') return false;
  int depth = 0;
  bool str = false;
  for (size_t i = 0; i < s.size(); ++i) {
    const char c = s[i];
    if (str) { if (c == '\\') ++i; else if (c == '"') str = false; continue; }
    if (c == '"') str = true;
    else if (c == '{' || c == '[') ++depth;
    else if (c == '}' || c == ']') { if (--depth == 0) return i + 1 == s.size(); if (depth < 0) return false; }
  }
  return false;
}

// RFC 6455's handshake: base64(SHA-1(key + its GUID)). SHA-1 only here, where the protocol fixes it (no secret rests on it).
static void sha1(const std::string &m, unsigned char out[20])
{
  uint32_t h[5] = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 };
  std::string d = m;
  d += (char)0x80;
  while (d.size() % 64 != 56) d += '\0';
  const unsigned long long bits = (unsigned long long)m.size() * 8;
  for (int i = 7; i >= 0; --i) d += (char)((bits >> (i * 8)) & 0xff);
  auto rol = [](uint32_t x, int n) { return (x << n) | (x >> (32 - n)); };
  for (size_t at = 0; at < d.size(); at += 64) {
    uint32_t w[80];
    for (int i = 0; i < 16; ++i)
      w[i] = (uint32_t)(unsigned char)d[at + 4 * i] << 24 | (uint32_t)(unsigned char)d[at + 4 * i + 1] << 16 | (uint32_t)(unsigned char)d[at + 4 * i + 2] << 8 | (unsigned char)d[at + 4 * i + 3];
    for (int i = 16; i < 80; ++i) w[i] = rol(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1);
    uint32_t a = h[0], b = h[1], c = h[2], e4 = h[3], e = h[4];
    for (int i = 0; i < 80; ++i) {
      const uint32_t f = i < 20 ? (b & c) | (~b & e4) : i < 40 ? b ^ c ^ e4 : i < 60 ? (b & c) | (b & e4) | (c & e4) : b ^ c ^ e4;
      const uint32_t k = i < 20 ? 0x5A827999 : i < 40 ? 0x6ED9EBA1 : i < 60 ? 0x8F1BBCDC : 0xCA62C1D6;
      const uint32_t t = rol(a, 5) + f + e + k + w[i];
      e = e4; e4 = c; c = rol(b, 30); b = a; a = t;
    }
    h[0] += a; h[1] += b; h[2] += c; h[3] += e4; h[4] += e;
  }
  for (int i = 0; i < 20; ++i) out[i] = (unsigned char)(h[i / 4] >> (24 - 8 * (i % 4)));
}
std::string webui_ws_accept(const std::string &key)
{
  unsigned char d[20];
  sha1(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11", d);
  static const char *b64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string o;
  for (int i = 0; i < 20; i += 3) {
    const uint32_t v = (uint32_t)d[i] << 16 | (i + 1 < 20 ? (uint32_t)d[i + 1] << 8 : 0) | (i + 2 < 20 ? d[i + 2] : 0);
    o += b64[(v >> 18) & 63]; o += b64[(v >> 12) & 63];
    o += i + 1 < 20 ? b64[(v >> 6) & 63] : '=';
    o += i + 2 < 20 ? b64[v & 63] : '=';
  }
  return o;
}

// Live to an audience (extension/audience.cpp sets these when it's linked in; webui.h). rt-audience
bool (*webui_listen_http)(unsigned long long, const WebReq &, bool) = nullptr;
void (*webui_listen_feed)(const double *, const double *, int, double) = nullptr;
int (*webui_listen_count)() = nullptr;
void (*webui_listen_stop)() = nullptr;
std::string (*webui_input_http)(const std::string &) = nullptr; // (remote control of a shared window: extension/remotectl.cpp. rt-share)

// ---- state -----------------------------------------------------------------------------------------------------------------------------
namespace {
std::mutex g_mx; // guards everything below
std::condition_variable g_cv; // (a topic changed, a client went, or stopping)
std::map<std::string, std::string> g_topics;
std::map<std::string, long long> g_topic_ver; // (the g_ver each topic last changed at: the stream sends only what changed. James, rt)
long long g_ver = 0, g_served = 0, g_refused = 0;
std::deque<std::pair<std::string, bool>> g_actions; // (each with whether a page on this computer sent it: webui_poll_here)
std::string g_folder, g_token, g_bind, g_err, g_poll_out, g_status_out;
bool g_poll_here = false;
int g_port = 0, g_clients = 0;
bool g_listening = false, g_wsa = false;
double g_engine_at = -1e9;
std::set<sock_t> g_active;
std::atomic<bool> g_stop{ false };
sock_t g_lsock = BAD_SOCK;
std::thread g_lthr;
struct ExitGuard { ~ExitGuard() { if (g_lthr.joinable()) g_lthr.detach(); } } g_exit_guard; // (as direct.cpp's: REAPER exiting without unload)
const int MAX_CLIENTS = 16;
const int LISTEN_EXTRA = 64; // (threads past MAX_CLIENTS that answer only /listen/, each for the moment a listener takes to join: 22 joining at once met the 16. rt-audience)
const size_t MAX_HEAD = 16 * 1024, MAX_BODY = 16 * 1024, MAX_FILE = 4 * 1024 * 1024, MAX_ACTIONS = 64, MAX_TOPIC = 1024 * 1024;
// A phone's take (lib/phonerec.lua): the recording, held until Lua saves it where the song wants it. 160 MB is 14 minutes of 48 kHz mono
// 32-bit float; two at most, the oldest let go (a page whose take is never placed can't fill memory).
const size_t MAX_UPLOAD = 160u * 1024 * 1024, MAX_UPLOADS = 2;
// A page's upload (a phone's take, a file dropped in the chat): in memory up to STREAM_MIN, past it on disk as it arrives (a 150 MB file isn't
// held in RAM), with its SHA-256 worked out by the thread that receives it, so Lua never reads the file whole on REAPER's main thread (rt-p5).
const size_t STREAM_MIN = 4u * 1024 * 1024;
struct Upload {
  std::string data;  // the bytes, when small
  std::string spool; // else the file they were written to (moved to where Lua says by webui_save_upload)
  std::string sha;   // lower-case hex: StudioSync_FileHash's definition (the bytes with each CR before an LF dropped, unless there is a NUL)
  size_t size = 0;
};
std::map<std::string, Upload> g_uploads; // id -> the upload
std::deque<std::string> g_upload_order;
// Files a page may download (GET /api/file?id=): Lua names each, the server never picks a path (the phone app's mix to play along to)
const size_t MAX_OFFERS = 64;
std::map<std::string, std::string> g_offers; // id -> the path
// Browser guests (webui.h). Their uploads are kept apart from the phones' (a guest's never pushes a phone's take out): one each, two at most.
std::map<std::string, WebGuest> g_guests; // gid -> the guest
std::deque<std::string> g_guest_uploads;  // their upload ids, oldest first (each id starts with its guest's gid)
const size_t MAX_GUESTS = 8, MAX_GUEST_UPLOADS = 2, GUEST_QUEUE = 8; // (GUEST_QUEUE: one guest's actions waiting, so a flood can't fill the queue)
std::map<std::string, int> g_pub_long; // public guests' event streams and sockets open (each holds one of the public port's request threads)
const int PUB_LONG = 2;                // at most, per public guest: the page's one stream and one socket (rt-guestnet)

double now_s() { return std::chrono::duration<double>(std::chrono::steady_clock::now().time_since_epoch()).count(); }
bool topic_ok(const char *t)
{
  if (!t || !(*t >= 'a' && *t <= 'z')) return false;
  size_t n = 0;
  for (const char *p = t; *p; ++p, ++n) if (!((*p >= 'a' && *p <= 'z') || (*p >= '0' && *p <= '9') || *p == '_' || *p == '-') || n >= 32) return false;
  return true;
}
void json_str(std::string &o, const std::string &s)
{
  o += '"';
  for (unsigned char c : s) {
    if (c == '"' || c == '\\') { o += '\\'; o += (char)c; }
    else if (c < 0x20) { char b[8]; snprintf(b, sizeof(b), "\\u%04x", c); o += b; }
    else o += (char)c;
  }
  o += '"';
}
// (under g_mx) What every page shows: the topics as Live sync last published them, and whether Live sync is still asking (5 s).
// since >= 0: only the topics changed after that version, marked "delta" (the event stream after its first: a big song's arrange view isn't
// sent again each time someone's cursor moves; a page keeps the topics it has. James, rt)
// only: that one topic and nothing else (a browser guest's stream: rt-browserjoin).
std::string snapshot_locked(long long since = -1, const std::string &only = "")
{
  std::string o = "{\"ver\":" + std::to_string(g_ver) + ",\"engine\":" + (now_s() - g_engine_at < 5 ? "true" : "false") +
                  (since >= 0 ? ",\"delta\":true" : "") + ",\"topics\":{";
  bool first = true;
  for (const auto &kv : g_topics) {
    if (!only.empty() && kv.first != only) continue;
    if (since >= 0 && g_topic_ver[kv.first] <= since) continue;
    if (!first) o += ',';
    first = false;
    json_str(o, kv.first);
    o += ':';
    o += kv.second;
  }
  return o + "}}";
}

void set_blocking(sock_t s, int timeout_ms)
{
#ifdef _WIN32
  u_long v = 0;
  ioctlsocket(s, FIONBIO, &v);
  DWORD t = (DWORD)timeout_ms;
  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (const char *)&t, sizeof(t));
  setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, (const char *)&t, sizeof(t));
#else
  fcntl(s, F_SETFL, fcntl(s, F_GETFL, 0) & ~O_NONBLOCK);
  timeval tv = { timeout_ms / 1000, (timeout_ms % 1000) * 1000 };
  setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  setsockopt(s, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
#ifdef SO_NOSIGPIPE
  int one = 1;
  setsockopt(s, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));
#endif
#endif
}
bool send_all(sock_t s, const std::string &d)
{
  for (size_t at = 0; at < d.size();) {
    const int k = (int)send(s, d.data() + at, (int)std::min<size_t>(d.size() - at, 65536), SEND_FLAGS);
    if (k <= 0) return false;
    at += (size_t)k;
  }
  return true;
}
const char *reason(int code)
{
  switch (code) {
  case 200: return "OK"; case 202: return "Accepted"; case 206: return "Partial Content"; case 416: return "Range Not Satisfiable"; case 303: return "See Other"; case 400: return "Bad Request"; case 403: return "Forbidden";
  case 404: return "Not Found"; case 405: return "Method Not Allowed"; case 413: return "Payload Too Large"; case 429: return "Too Many Requests"; case 503: return "Service Unavailable";
  default: return "Error";
  }
}
// (no-referrer: a first visit's URL carries the token; the CSP lets the pages load nothing but their own files, so a chat message can't
// become script even if a page ever put one into HTML)
const char *SAFE_HEADERS = "Cache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nReferrer-Policy: no-referrer\r\n"
  "Content-Security-Policy: default-src 'self'; img-src 'self' data:; frame-ancestors 'none'\r\n";
void answer(sock_t s, int code, const char *ctype, const std::string &body, const std::string &extra = "")
{
  std::string h = "HTTP/1.1 " + std::to_string(code) + " " + reason(code) + "\r\nContent-Type: " + ctype + "\r\nContent-Length: " +
                  std::to_string(body.size()) + "\r\n" + SAFE_HEADERS + extra + "Connection: close\r\n\r\n";
  send_all(s, h + body);
}

#ifdef _WIN32
FILE *open_read(const std::string &p)
{
  const int n = MultiByteToWideChar(CP_UTF8, 0, p.c_str(), -1, nullptr, 0);
  std::wstring w(n > 0 ? n : 1, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, p.c_str(), -1, &w[0], n);
  const DWORD at = GetFileAttributesW(w.c_str());
  if (at == INVALID_FILE_ATTRIBUTES || (at & FILE_ATTRIBUTE_DIRECTORY)) return nullptr;
  return _wfopen(w.c_str(), L"rb");
}
#else
FILE *open_read(const std::string &p)
{
  struct stat st;
  if (stat(p.c_str(), &st) != 0 || !S_ISREG(st.st_mode)) return nullptr;
  return fopen(p.c_str(), "rb");
}
#endif
bool read_page(const std::string &folder, const std::string &rel, std::string &out)
{
  if (folder.empty()) return false;
  FILE *f = open_read(folder + "/" + rel);
  if (!f) return false;
  char b[16384];
  size_t n;
  out.clear();
  while ((n = fread(b, 1, sizeof(b), f)) > 0 && out.size() <= MAX_FILE) out.append(b, n);
  fclose(f);
  return out.size() <= MAX_FILE;
}

// The event stream: everything now, then the topics that changed whenever one does (or just "engine" when Live sync starts or stops asking);
// a comment every 15 s keeps phones' and proxies' idle timers from closing it.
// gid: a browser guest's stream, only its own topic "guest-<gid>", ended when the guest is (rt-browserjoin).
bool guest_on_locked(const std::string &gid) { auto it = g_guests.find(gid); return it != g_guests.end() && !it->second.session.empty() && now_s() < it->second.until; }
void events(sock_t s, const std::string &gid = "")
{
  if (!send_all(s, std::string("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n") + SAFE_HEADERS + "Connection: keep-alive\r\n\r\nretry: 2000\n\n")) return;
  const std::string only = gid.empty() ? "" : "guest-" + gid;
  long long sent_ver = -1, sent_tv = -1;
  bool sent_engine = false;
  double ping_at = now_s();
  for (;;) {
    std::string data;
    {
      std::unique_lock<std::mutex> l(g_mx);
      g_cv.wait_for(l, std::chrono::seconds(1), [&] { return g_stop || g_ver != sent_ver; });
      if (g_stop || (!gid.empty() && !guest_on_locked(gid))) return;
      const bool engine = now_s() - g_engine_at < 5;
      const auto tv = only.empty() ? g_ver : (g_topic_ver.count(only) ? g_topic_ver[only] : 0); // (a guest's: only when its own topic moved)
      if (only.empty() ? (g_ver != sent_ver || engine != sent_engine) : (tv != sent_tv || engine != sent_engine)) {
        data = snapshot_locked(sent_tv < 0 ? -1 : sent_ver, only); // (-1 the first time: everything)
        sent_tv = tv;
        sent_engine = engine;
      }
      sent_ver = g_ver;
    }
    if (!data.empty()) {
      for (char &c : data) if (c == '\n' || c == '\r') c = ' '; // (one event is one data line)
      if (!send_all(s, "data: " + data + "\n\n")) return;
      ping_at = now_s();
    } else if (now_s() - ping_at > 15) {
      if (!send_all(s, ": ping\n\n")) return;
      ping_at = now_s();
    }
  }
}

// A phone's take, its raw bytes (Content-Length, no more than MAX_UPLOAD): kept under a new id for StudioSync_WebUISaveUpload. -> { ok, id }
// gid: a browser guest's take: its id starts with the gid (Lua takes only those from that guest), its earlier one let go, two guests' at most.
std::string rand_hex(int words) // (under g_mx: random_device isn't shared between threads)
{
  static std::random_device rd;
  std::string o;
  char b[12];
  for (int i = 0; i < words; ++i) { snprintf(b, sizeof(b), "%08x", (unsigned)rd()); o += b; }
  return o;
}
// ---- uploads on disk, and their hash ---------------------------------------------------------------------------------------------------
// A streaming SHA-256 (FIPS 180-4), as direct_sha256 but fed in pieces.
struct Sha256 {
  uint32_t h[8] = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 };
  unsigned char buf[64];
  size_t fill = 0;
  uint64_t total = 0;
  static uint32_t rr(uint32_t x, int n) { return (x >> n) | (x << (32 - n)); }
  void block(const unsigned char *p)
  {
    static const uint32_t K[64] = { 0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be,
      0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354,
      0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08,
      0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7,
      0xc67178f2 };
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) w[i] = ((uint32_t)p[i * 4] << 24) | ((uint32_t)p[i * 4 + 1] << 16) | ((uint32_t)p[i * 4 + 2] << 8) | p[i * 4 + 3];
    for (int i = 16; i < 64; ++i) {
      const uint32_t s0 = rr(w[i - 15], 7) ^ rr(w[i - 15], 18) ^ (w[i - 15] >> 3), s1 = rr(w[i - 2], 17) ^ rr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }
    uint32_t v[8];
    memcpy(v, h, sizeof v);
    for (int i = 0; i < 64; ++i) {
      const uint32_t t1 = v[7] + (rr(v[4], 6) ^ rr(v[4], 11) ^ rr(v[4], 25)) + ((v[4] & v[5]) ^ (~v[4] & v[6])) + K[i] + w[i];
      const uint32_t t2 = (rr(v[0], 2) ^ rr(v[0], 13) ^ rr(v[0], 22)) + ((v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]));
      v[7] = v[6]; v[6] = v[5]; v[5] = v[4]; v[4] = v[3] + t1; v[3] = v[2]; v[2] = v[1]; v[1] = v[0]; v[0] = t1 + t2;
    }
    for (int i = 0; i < 8; ++i) h[i] += v[i];
  }
  void feed(const unsigned char *p, size_t n)
  {
    total += n;
    while (n) {
      const size_t k = std::min(n, sizeof(buf) - fill);
      memcpy(buf + fill, p, k);
      fill += k; p += k; n -= k;
      if (fill == sizeof(buf)) { block(buf); fill = 0; }
    }
  }
  std::string hex()
  {
    const uint64_t bits = total * 8;
    unsigned char pad[72] = { 0x80 };
    const size_t padn = (fill < 56 ? 56 : 120) - fill;
    unsigned char len[8];
    for (int i = 0; i < 8; ++i) len[i] = (unsigned char)(bits >> (56 - 8 * i));
    feed(pad, padn);
    feed(len, 8);
    char o[65];
    for (int i = 0; i < 8; ++i) snprintf(o + i * 8, 9, "%08x", h[i]);
    return std::string(o, 64);
  }
};
// What StudioSync_FileHash gives for the same bytes (extension/sign.cpp as_signed): the hash of the bytes with every CR that's followed by an LF
// dropped, unless a NUL is anywhere in them (binary: as they are). A file's end isn't known in advance, so both are worked out, and the right one picked.
struct UpHash {
  Sha256 raw, norm;
  bool nul = false, cr = false;
  void feed(const char *p, size_t n)
  {
    raw.feed((const unsigned char *)p, n);
    for (size_t i = 0; i < n; ++i) {
      const unsigned char c = (unsigned char)p[i];
      if (c == 0) nul = true;
      if (cr && c != '\n') norm.feed((const unsigned char *)"\r", 1); // (a CR not before an LF stays)
      cr = false;
      if (c == '\r') cr = true; else norm.feed(&c, 1);
    }
  }
  std::string hex()
  {
    if (nul) return raw.hex();
    if (cr) { norm.feed((const unsigned char *)"\r", 1); cr = false; } // (a CR at the very end stays)
    return norm.hex();
  }
};
std::string spool_dir()
{
#ifdef _WIN32
  wchar_t w[MAX_PATH + 2];
  const DWORD n = GetTempPathW(MAX_PATH, w);
  if (n == 0 || n > MAX_PATH) return "";
  char u[MAX_PATH * 4];
  const int k = WideCharToMultiByte(CP_UTF8, 0, w, (int)n, u, (int)sizeof u, nullptr, nullptr);
  return k > 0 ? std::string(u, (size_t)k) : "";
#else
  const char *t = getenv("TMPDIR");
  std::string d = t && *t ? t : "/tmp";
  if (d.back() != '/') d += '/';
  return d;
#endif
}
#ifdef _WIN32
std::wstring wide_path(const std::string &u)
{
  const int n = MultiByteToWideChar(CP_UTF8, 0, u.c_str(), -1, nullptr, 0);
  std::wstring w(n > 0 ? n : 1, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, u.c_str(), -1, &w[0], n);
  return w;
}
#endif
FILE *open_wb(const std::string &path)
{
#ifdef _WIN32
  return _wfopen(wide_path(path).c_str(), L"wb");
#else
  return fopen(path.c_str(), "wb");
#endif
}
void remove_file(const std::string &path)
{
#ifdef _WIN32
  DeleteFileW(wide_path(path).c_str());
#else
  unlink(path.c_str());
#endif
}
// Put the spool file at `to` (a rename: instant on one volume; across volumes a copy, on the caller's thread). -> whether it's there.
bool move_file(const std::string &from, const std::string &to)
{
#ifdef _WIN32
  return MoveFileExW(wide_path(from).c_str(), wide_path(to).c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_COPY_ALLOWED) != 0;
#else
  if (rename(from.c_str(), to.c_str()) == 0) return true;
  FILE *in = fopen(from.c_str(), "rb"), *out = in ? fopen(to.c_str(), "wb") : nullptr;
  bool ok = in && out;
  std::string chunk(65536, '\0');
  size_t k;
  while (ok && (k = fread(&chunk[0], 1, chunk.size(), in)) > 0) ok = fwrite(chunk.data(), 1, k, out) == k;
  if (in) fclose(in);
  if (out && fclose(out) != 0) ok = false;
  if (ok) unlink(from.c_str()); else if (out) unlink(to.c_str());
  return ok;
#endif
}
// Let an upload go (g_mx held), its spool file with it.
void upload_erase_locked(const std::string &id)
{
  auto it = g_uploads.find(id);
  if (it == g_uploads.end()) return;
  if (!it->second.spool.empty()) remove_file(it->second.spool);
  g_uploads.erase(it);
}
void upload(sock_t s, const WebReq &r, std::string body, const std::string &gid = "")
{
  const std::string cl = header(r, "content-length");
  const long long n = cl.empty() || cl.size() > 12 || cl.find_first_not_of("0123456789") != std::string::npos ? -1 : atoll(cl.c_str());
  if (n <= 0 || (size_t)n > MAX_UPLOAD) return answer(s, 413, "application/json", "{\"ok\":false,\"why\":\"too big\"}");
  set_blocking(s, 30000); // (a phone on a slow connection: 30 s without a byte is a phone that's gone)
  // (past STREAM_MIN the bytes go to a file as they come, and are hashed as they come: nothing is held whole, nothing is read again later)
  Upload up;
  up.size = (size_t)n;
  UpHash hash;
  FILE *sp = nullptr;
  if ((size_t)n > STREAM_MIN) {
    std::string dir = spool_dir(), name;
    {
      std::lock_guard<std::mutex> l(g_mx);
      name = "studiosync-upload-" + rand_hex(4) + ".part";
    }
    if (!dir.empty() && (sp = open_wb(dir + name))) up.spool = dir + name;
  }
  bool ok = true;
  auto take = [&](const char *p, size_t k) {
    hash.feed(p, k);
    if (sp) { if (fwrite(p, 1, k, sp) != k) ok = false; } else up.data.append(p, k);
  };
  auto abandon = [&]() { if (sp) fclose(sp); sp = nullptr; if (!up.spool.empty()) remove_file(up.spool); };
  if (!sp) up.data.reserve((size_t)n);
  size_t got = std::min(body.size(), (size_t)n);
  take(body.data(), got);
  std::string chunk(65536, '\0');
  while (got < (size_t)n && ok) {
    const int k = (int)recv(s, &chunk[0], (int)std::min<size_t>(chunk.size(), (size_t)n - got), 0);
    if (k <= 0) { abandon(); return; }
    take(chunk.data(), (size_t)k);
    got += (size_t)k;
  }
  if (sp && fclose(sp) != 0) ok = false;
  sp = nullptr;
  if (!ok) { abandon(); return answer(s, 507, "application/json", "{\"ok\":false,\"why\":\"disk\"}"); }
  up.sha = hash.hex();
  std::string id;
  {
    std::lock_guard<std::mutex> l(g_mx);
    id = gid + rand_hex(2);
    if (!gid.empty()) {
      if (!guest_on_locked(gid)) { if (!up.spool.empty()) remove_file(up.spool); return answer(s, 403, "application/json", "{\"ok\":false,\"why\":\"ended\"}"); } // (kicked while it came)
      for (auto it = g_guest_uploads.begin(); it != g_guest_uploads.end();)
        if (it->compare(0, gid.size(), gid) == 0) { upload_erase_locked(*it); it = g_guest_uploads.erase(it); } else ++it;
      while (g_guest_uploads.size() >= MAX_GUEST_UPLOADS) { upload_erase_locked(g_guest_uploads.front()); g_guest_uploads.pop_front(); }
      g_guest_uploads.push_back(id);
    } else {
      while (g_upload_order.size() >= MAX_UPLOADS) { upload_erase_locked(g_upload_order.front()); g_upload_order.pop_front(); }
      g_upload_order.push_back(id);
    }
    g_uploads[id] = std::move(up);
  }
  answer(s, 200, "application/json", std::string("{\"ok\":true,\"id\":\"") + id + "\"}");
}

// An offered file's type, by its name: video and pictures typed so a <video> or <img> takes them (the Project page's thumbnails); anything
// else as bytes. Never a type a browser would run (no HTML, SVG or script). (rt-video2)
const char *offer_type(const std::string &path)
{
  const size_t dot = path.rfind('.');
  const std::string ext = dot == std::string::npos ? "" : lower(path.substr(dot + 1));
  static const struct { const char *ext, *type; } types[] = { { "mp4", "video/mp4" }, { "m4v", "video/mp4" }, { "mov", "video/quicktime" },
    { "opus", "audio/ogg" }, // (History's previews, lib/histhear.lua: Ogg Opus; Safari won't play one sent as bytes. rt-history2)
    { "webm", "video/webm" }, { "mkv", "video/x-matroska" }, { "png", "image/png" }, { "jpg", "image/jpeg" }, { "jpeg", "image/jpeg" }, { "gif", "image/gif" } };
  for (const auto &t : types) if (ext == t.ext) return t.type;
  return "application/octet-stream";
}
// "bytes=a-b", "bytes=a-" or "bytes=-n" (one range only) against a file of n bytes -> the first and last byte; false when there's no range to
// honour (absent, several, or malformed: the whole file); `bad` when it's past the end (416).
bool byte_range(const std::string &h, long long n, long long &a, long long &z, bool &bad)
{
  bad = false;
  if (h.compare(0, 6, "bytes=") != 0 || h.find(',') != std::string::npos) return false;
  const std::string v = h.substr(6);
  const size_t dash = v.find('-');
  if (dash == std::string::npos || v.find_first_not_of("0123456789-") != std::string::npos || v.size() > 40) return false;
  const std::string l = v.substr(0, dash), r = v.substr(dash + 1);
  if (r.find('-') != std::string::npos || (l.empty() && r.empty())) return false;
  if (l.empty()) { const long long k = atoll(r.c_str()); if (k <= 0) { bad = true; return false; } a = std::max(0LL, n - k); z = n - 1; }
  else { a = atoll(l.c_str()); z = r.empty() ? n - 1 : std::min(atoll(r.c_str()), n - 1); }
  if (a >= n || z < a) { bad = true; return false; }
  return true;
}
// A file Lua offered, streamed as it's read (a mix can be 100 MB: never held in memory whole). A byte range is answered (206): a <video>
// seeks by asking for one, and Safari plays nothing from a server that can't. (rt-video2)
void send_file(sock_t s, const std::string &id, const std::string &range = "")
{
  std::string path;
  { std::lock_guard<std::mutex> l(g_mx); auto it = g_offers.find(id); if (it != g_offers.end()) path = it->second; }
  FILE *f = path.empty() ? nullptr : open_read(path);
  if (!f) return answer(s, 404, "text/plain", "not found\n");
#ifdef _WIN32
  _fseeki64(f, 0, SEEK_END); const long long n = _ftelli64(f); _fseeki64(f, 0, SEEK_SET);
#else
  fseeko(f, 0, SEEK_END); const long long n = (long long)ftello(f); fseeko(f, 0, SEEK_SET);
#endif
  if (n < 0) { fclose(f); return answer(s, 404, "text/plain", "not found\n"); }
  long long a = 0, z = n - 1;
  bool bad = false;
  const bool part = byte_range(range, n, a, z, bad);
  if (bad) { fclose(f); return answer(s, 416, "text/plain", "", "Content-Range: bytes */" + std::to_string(n) + "\r\n"); }
#ifdef _WIN32
  if (part) _fseeki64(f, a, SEEK_SET);
#else
  if (part) fseeko(f, (off_t)a, SEEK_SET);
#endif
  set_blocking(s, 30000); // (a phone on a slow connection)
  bool ok = send_all(s, std::string(part ? "HTTP/1.1 206 Partial Content\r\n" : "HTTP/1.1 200 OK\r\n") + "Content-Type: " + offer_type(path) +
                            "\r\nContent-Length: " + std::to_string(z - a + 1) + "\r\nAccept-Ranges: bytes\r\n" +
                            (part ? "Content-Range: bytes " + std::to_string(a) + "-" + std::to_string(z) + "/" + std::to_string(n) + "\r\n" : "") +
                            SAFE_HEADERS + "Connection: close\r\n\r\n");
  std::string b(65536, '\0');
  long long left = z - a + 1;
  size_t k;
  while (ok && left > 0 && (k = fread(&b[0], 1, (size_t)std::min<long long>(left, (long long)b.size()), f)) > 0) { ok = send_all(s, b.substr(0, k)); left -= (long long)k; }
  fclose(f);
}

// ---- a screen share's sound: REAPER's mix for this computer's pages (GET /api/mix; webui.h) ------------------------------------------
// One writer (the audio thread) and a few readers, each with its own place: a reader copies what's new, then checks the writer hasn't come
// round over it meanwhile (a reader that slow skips ahead). shortcut: 16-bit little-endian (every target StudioSync builds for is), stereo
// from the first output pair only; a master routed elsewhere needs a pair choice.
const unsigned long long MIX_N = 1ull << 17; // frames kept: 2.7 s at 48 kHz
const int MIX_STREAMS = 4;
short g_mix[MIX_N * 2];
std::atomic<unsigned long long> g_mix_w{ 0 };
std::atomic<double> g_mix_sr{ 0 };
std::atomic<int> g_mix_on{ 0 };
short mix16(double v) { v *= 32767.0; return (short)(v >= 32767.0 ? 32767 : v <= -32768.0 ? -32768 : v >= 0 ? v + 0.5 : v - 0.5); }
void mix_stream(sock_t s)
{
  if (g_mix_on.fetch_add(1) >= MIX_STREAMS) { g_mix_on.fetch_sub(1); return answer(s, 503, "text/plain", "busy\n"); }
  struct Off { ~Off() { g_mix_on.fetch_sub(1); } } off;
  const unsigned long long w0 = g_mix_w.load(std::memory_order_acquire);
  // (1.5 s by the clock, not by count: a loaded Mac's 10 ms sleeps run long, and a page waiting longer looks like a dead server)
  for (const double until = now_s() + 1.5; !g_stop && now_s() < until && g_mix_w.load(std::memory_order_acquire) == w0;) std::this_thread::sleep_for(std::chrono::milliseconds(10));
  const double sr = g_mix_sr.load();
  if (g_mix_w.load(std::memory_order_acquire) == w0 || sr < 8000 || sr > 768000) // (the hook goes in from REAPER's main thread within a moment)
    return answer(s, 503, "text/plain; charset=utf-8", "REAPER's audio isn't running, or this extension can't hear it.\n");
  if (!send_all(s, "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nX-Rate: " + std::to_string((long long)sr) + "\r\nX-Channels: 2\r\n" + SAFE_HEADERS + "Connection: close\r\n\r\n")) return;
  unsigned long long pos = g_mix_w.load(std::memory_order_acquire);
  double fed_at = now_s();
  std::string out;
  while (!g_stop) {
    std::this_thread::sleep_for(std::chrono::milliseconds(10));
    if (g_mix_sr.load() != sr) return; // (a new rate: the page starts again with it)
    const unsigned long long w = g_mix_w.load(std::memory_order_acquire);
    if (w == pos) { if (now_s() - fed_at > 5) return; continue; } // (REAPER's audio stopped: the page says so and asks again)
    if (w < pos || w - pos > MIX_N / 2) pos = w - std::min(w, (unsigned long long)(sr * 0.05)); // (far behind: from now)
    fed_at = now_s();
    out.clear();
    for (unsigned long long at = pos; at < w;) { // (two pieces where it wraps)
      const unsigned long long i = at % MIX_N, n = std::min(w - at, MIX_N - i);
      out.append((const char *)&g_mix[i * 2], (size_t)(n * 4));
      at += n;
    }
    if (g_mix_w.load(std::memory_order_acquire) - pos > MIX_N) { pos = w; continue; } // (written over while copying: dropped)
    if (!send_all(s, out)) return;
    pos = w;
  }
}

// ---- a browser guest's live audio (GET /api/guest/live, a WebSocket; webui.h) ----------------------------------------------------------
// Down: the session mix ring (as REAPER's mix above, fed after live audio added the bandmates), each frame [SG1\0][u32 rate][f64 link-clock
// time of its first sample][16-bit stereo]. The time comes from a seqlock'd stamp the audio thread writes per block (its frame count and
// direct_now). Up: [16-bit mono] at that rate into the guest's own ring, which the audio thread drains: heard once GUP_TARGET has come,
// trimmed back to it when more than GUP_OVER piles up (a burst after a stall), silent on an underrun until it has refilled. The page runs
// its audio at REAPER's rate, but its sound card's clock isn't REAPER's: the ring is read at 1 + R + P (gpace below) through a 4-point
// Hermite, so that drift no longer shows as a skip or a gap every few minutes (rt-p11, backlog 1.19; the page's own side:
// lib/webui/guestworklet.js). Guests hear each other (rt-p11, 1.22): each slot's `oth` holds the other live guests' sum at the session
// mix's frames, which its sender adds; and listeners hear them (webui_listen_feed after).
// gpace (rt-audio3; lib/webui/guestworklet.js ssPace, the same control, as extension/rtaudio.cpp's read-rate control): once a GPACE_WIN,
// P = GPACE_KP x (the window's mean fill - its size), within GPACE_P (0.1 %; it was 0.3 %), brings the level back; R, the guest's clock against REAPER's
// as learned (within GPACE_R), integrates the error only while P isn't getting its way (the level, against GPACE_BACK windows ago, came
// back less than half of what P alone did since). It was 1 + (fill - size) x 0.05 within 0.5 %, level only: behind a burst the ring sat over
// its size and was read off at the full 0.5 % for most of a minute, here and again in the hearing guest's page, so a guest was heard up
// to 0.85 % sharp (rt-t1). And a guest's ring starts AT its size: what piled up behind a pause is skipped while it's silent anyway.
// Round 2 (rt-r5: a guest over a link that held its sound 150-750 ms): the ring's size was a fixed 60 ms and ran dry at every hold, 437
// times in 15 minutes; it now grows after an underrun, up to GUP_MAX, and comes back GUP_SHRINK at a time after `need` s without
// one, `need` doubling when a shrink is followed by an underrun (as the guest page's own buffer, lib/webui/guestworklet.js). And the level
// gpace holds is a time: what waits plus how long ago the guest's newest piece came (`arr`), so it holds still while the link holds
// pieces and lets them go together; a window whose level jumped more than GPACE_JUMP isn't a rate. A ring that ran dry grows when the
// guest's sound comes again: to the hold that did it and a step, when that was longer than its size (`gap`), and not at all after a wait
// of GUP_HOLD_MAX or more (a pause, not the link).
const unsigned long long GMIX_N = 1ull << 17;
const double GFRESH_OVER = 0.06;
// gpace itself: the light law, written once in extension/pace.h (pace::Lite; the pages' ssPace is pinned to it by tests/fixtures/pace_lite.json). rt-audio4
using GPace = pace::Lite;
const double GPACE_R = pace::LITE_R, GPACE_P = pace::LITE_P;
short g_gmix[GMIX_N * 2];
std::atomic<unsigned long long> g_gmix_w{ 0 };
std::atomic<double> g_gmix_sr{ 0 };
std::atomic<unsigned> g_gstamp_seq{ 0 };
std::atomic<unsigned long long> g_gstamp_w{ 0 };
std::atomic<double> g_gstamp_t{ 0 };
std::atomic<double> g_gstamp_pos{ 0 }, g_gpre_pos{ 0 }; // (the stamped block's play position; the pre call's, for the next stamp. rt-l7fix)
std::atomic<bool> g_gstamp_play{ false }, g_gpre_play{ false };
const int GUEST_LIVE = 4;             // guests live at once (lib/guestweb.lua MAX: 4 at a time; it was 2 while they couldn't hear each other)
const unsigned long long GUP_N = 1ull << 16; // frames of a guest's sound waiting: 1.36 s at 48 kHz
const double GUP_TARGET = 0.06, GUP_MAX = 0.8, GUP_HOLD_MAX = 1, GUP_GROW = 0.02, GUP_SHRINK = 0.01, GUP_NEED = 60, GUP_NEED_MAX = 960, GUP_OVER = 0.15; // s
const size_t WS_MAX = 65536;           // bytes in one frame from a guest (a 10 ms message is ~1 KB)
struct GuestSlot {
  std::atomic<int> taken{ 0 };         // 0 free, 2 being set up, 1 live
  char gid[17] = {};
  float ring[GUP_N];
  std::atomic<unsigned long long> w{ 0 }, r{ 0 };
  std::atomic<bool> playing{ false };
  std::atomic<float> gain{ 1.f }, peak{ 0.f };
  std::atomic<long long> under{ 0 }, drops{ 0 };
  double frac = 0, fresh = 0;          // (the audio thread's: the read position past r; s since it started playing)
  std::atomic<double> size{ GUP_TARGET }; // (the ring's size now, s: the audio thread's, read for the status)
  double need = GUP_NEED, calm = 0, shrunk = 1e9; // (the audio thread's: s without an underrun before a shrink; s since one; s since it shrank)
  std::atomic<double> arr{ 0 };        // (when the guest's newest piece came, now_s: its socket's thread)
  std::atomic<double> gap{ 0 };        // (the longest wait between two of its pieces since the audio thread last took it, s)
  bool dry = false;                    // (the audio thread's: it ran dry, and hasn't sized itself to the hold yet)
  GPace pace;                          // (and its read rate: gpace)
  short oth[GMIX_N];                   // (the other live guests' sum at each session-mix frame: the audio thread writes, this guest's sender adds)
};
GuestSlot g_gslot[GUEST_LIVE];
float g_gv[GUEST_LIVE][8192];          // (the audio thread's: each guest's block as heard)
float hermite4(float a, float b, float c, float d, float t) // (4-point, 3rd-order: b at t 0, c at t 1)
{
  const float c1 = 0.5f * (c - a), c2 = a - 2.5f * b + 2 * c - 0.5f * d, c3 = 0.5f * (d - a) + 1.5f * (b - c);
  return ((c3 * t + c2) * t + c1) * t + b;
}
std::atomic<int> g_guests_live{ 0 };
float g_talk[8192];                    // (the audio thread's own: the guests it heard in the last post call, for the next pre call's Talk)
int g_talk_n = 0;

bool ws_send(sock_t s, int op, const char *d, size_t n)
{
  std::string h(1, (char)(0x80 | op));
  if (n < 126) h += (char)n;
  else if (n < 65536) { h += (char)126; h += (char)(n >> 8); h += (char)(n & 255); }
  else { h += (char)127; for (int i = 7; i >= 0; --i) h += (char)((unsigned long long)n >> (8 * i) & 255); }
  return send_all(s, h + std::string(d, n));
}
double gstamp_time(unsigned long long pos, double sr) // (the link clock of session-mix frame pos)
{
  for (int i = 0; i < 100; ++i) {
    const unsigned q = g_gstamp_seq.load(std::memory_order_acquire);
    const unsigned long long w = g_gstamp_w.load(std::memory_order_relaxed);
    const double t = g_gstamp_t.load(std::memory_order_relaxed);
    std::atomic_thread_fence(std::memory_order_acquire);
    if (!(q & 1) && q == g_gstamp_seq.load(std::memory_order_relaxed)) return t + ((double)pos - (double)w) / sr;
  }
  return direct_now();
}
void guest_live(sock_t s, const WebReq &r, const std::string &gid)
{
  const std::string key = header(r, "sec-websocket-key");
  if (lower(header(r, "upgrade")) != "websocket" || lower(header(r, "connection")).find("upgrade") == std::string::npos ||
      header(r, "sec-websocket-version") != "13" || key.size() != 24)
    return answer(s, 400, "text/plain", "this is a WebSocket\n");
  for (auto &g : g_gslot) if (g.taken.load() == 1 && gid == g.gid) return answer(s, 409, "text/plain", "already live in another window\n");
  GuestSlot *slot = nullptr;
  for (auto &g : g_gslot) { int z = 0; if (g.taken.compare_exchange_strong(z, 2)) { slot = &g; break; } }
  if (!slot) return answer(s, 503, "text/plain", "four guests are live already\n");
  snprintf(slot->gid, sizeof(slot->gid), "%s", gid.c_str());
  slot->w.store(0); slot->r.store(0); slot->playing.store(false); slot->peak.store(0); slot->under.store(0); slot->drops.store(0);
  slot->frac = 0; slot->fresh = 0; slot->pace = GPace();
  slot->size.store(GUP_TARGET); slot->need = GUP_NEED; slot->calm = 0; slot->shrunk = 1e9; slot->arr.store(now_s()); slot->gap.store(0); slot->dry = false;
  { std::lock_guard<std::mutex> l(g_mx); auto it = g_guests.find(gid); slot->gain.store(it != g_guests.end() ? it->second.gain : 1.f); }
  slot->taken.store(1, std::memory_order_release);
  g_guests_live.fetch_add(1);
  struct Free { GuestSlot *s; ~Free() { g_guests_live.fetch_sub(1); s->taken.store(0, std::memory_order_release); } } free_slot{ slot };
  if (!send_all(s, "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + webui_ws_accept(key) + "\r\n\r\n")) return;
  int one = 1;
  setsockopt(s, IPPROTO_TCP, TCP_NODELAY, (const char *)&one, sizeof(one)); // (10 ms frames: no Nagle wait)
  set_blocking(s, 2000); // (a guest that takes nothing for 2 s is gone)
  std::string in, pcm;
  unsigned long long pos = g_gmix_w.load(std::memory_order_acquire);
  double check_at = 0, sec_at = now_s();
  long long sec_frames = 0;
  char b[16384];
  while (!g_stop) {
#ifdef _WIN32
    WSAPOLLFD p = { s, POLLIN, 0 };
    const int ready = WSAPoll(&p, 1, 5);
#else
    pollfd p = { s, POLLIN, 0 };
    const int ready = poll(&p, 1, 5);
#endif
    if (ready < 0) return;
    if (ready > 0) {
      const int k = (int)recv(s, b, sizeof(b), 0);
      if (k <= 0) return;
      in.append(b, (size_t)k);
    }
    while (in.size() >= 2) { // (each whole frame in: masked, unfragmented, no bigger than WS_MAX)
      const unsigned char b0 = (unsigned char)in[0], b1 = (unsigned char)in[1];
      if (!(b1 & 0x80) || !(b0 & 0x80) || (b0 & 0x70)) return; // (a client's frames are masked; no fragments, no extensions)
      size_t n = b1 & 127, hl = 2;
      if (n == 126) { if (in.size() < 4) break; n = (size_t)(unsigned char)in[2] << 8 | (unsigned char)in[3]; hl = 4; }
      else if (n == 127) return;
      if (n > WS_MAX) return;
      if (in.size() < hl + 4 + n) break;
      std::string d = in.substr(hl + 4, n);
      for (size_t i = 0; i < n; ++i) d[i] = (char)(d[i] ^ in[hl + (i & 3)]);
      in.erase(0, hl + 4 + n);
      const int op = b0 & 15;
      if (op == 8) { ws_send(s, 8, "", 0); return; }
      if (op == 9) { if (!ws_send(s, 10, d.data(), std::min<size_t>(n, 125))) return; continue; }
      if (op != 2) continue; // (text, pong: nothing to do)
      const unsigned long long frames = n / 2;
      const double sr = g_gmix_sr.load();
      sec_frames += (long long)frames;
      { // (far faster than sound, past a second's burst after a stall: not a guest's page)
        const double el = now_s() - sec_at, rmax = std::max(48000.0, sr);
        if ((double)sec_frames > 3 * rmax * el + rmax) return;
        if (el >= 2) { sec_at = now_s(); sec_frames = 0; }
      }
      const unsigned long long w = slot->w.load(std::memory_order_relaxed), rd = slot->r.load(std::memory_order_acquire);
      if (w - rd + frames > GUP_N) { slot->drops.fetch_add(1); continue; } // (the audio thread isn't taking it: REAPER's audio stopped)
      for (unsigned long long i = 0; i < frames; ++i) {
        short v;
        memcpy(&v, &d[(size_t)i * 2], 2);
        slot->ring[(w + i) % GUP_N] = (float)v / 32768.f;
      }
      slot->w.store(w + frames, std::memory_order_release);
      { // (when it came, and the longest wait between two pieces: how long the guest's link holds them)
        const double t = now_s(), wait = t - slot->arr.exchange(t, std::memory_order_relaxed);
        if (wait > slot->gap.load(std::memory_order_relaxed)) slot->gap.store(wait, std::memory_order_relaxed);
      }
    }
    if (in.size() > 4 * WS_MAX) return;
    const double sr = g_gmix_sr.load();
    unsigned long long w = g_gmix_w.load(std::memory_order_acquire);
    if (sr >= 8000 && sr <= 768000 && w != pos) {
      if (w < pos || w - pos > GMIX_N / 2) pos = w - std::min(w, (unsigned long long)(sr * 0.05)); // (far behind: from now)
      while (w - pos >= (unsigned long long)(sr * 0.005)) { // (5 ms at least a frame, 4096 frames at most)
        const unsigned long long n = std::min<unsigned long long>(w - pos, 4096);
        const unsigned rate = (unsigned)sr;
        const double t = gstamp_time(pos, sr);
        pcm.assign("SG1\0", 4);
        pcm.append((const char *)&rate, 4);
        pcm.append((const char *)&t, 8);
        for (unsigned long long at = pos; at < pos + n; ++at) { // (the session mix and the other guests: each guest hears the rest, not itself)
          const unsigned long long i = at % GMIX_N;
          const int o = slot->oth[i];
          const short d[2] = { (short)std::max(-32768, std::min(32767, g_gmix[i * 2] + o)), (short)std::max(-32768, std::min(32767, g_gmix[i * 2 + 1] + o)) };
          pcm.append((const char *)d, 4);
        }
        if (g_gmix_w.load(std::memory_order_acquire) - pos > GMIX_N) { pos = g_gmix_w.load(); break; } // (written over while copying)
        if (!ws_send(s, 2, pcm.data(), pcm.size())) return;
        pos += n;
      }
    }
    if (now_s() - check_at > 0.1) { // (kicked or run out: closed; the host's level for them)
      check_at = now_s();
      std::lock_guard<std::mutex> l(g_mx);
      if (!guest_on_locked(gid)) { ws_send(s, 8, "\x03\xf0", 2); return; } // (1008: policy)
      slot->gain.store(g_guests[gid].gain);
    }
  }
}

// An action's body (rest: what came with the head), read and queued for Lua: a page's, or a guest's wrapped as theirs (gid), or remote control's
// answered at once (input). here: from this computer's own page (webui_poll_here).
void post_body(sock_t s, const WebReq &r, std::string body, const std::string &gid, bool input, bool here)
{
  const std::string cl = header(r, "content-length");
  const long long n = cl.empty() ? -1 : atoll(cl.c_str());
  if (n <= 0 || (size_t)n > MAX_BODY || cl.find_first_not_of("0123456789") != std::string::npos) return answer(s, 413, "text/plain", "too big\n");
  char chunk[4096];
  while (body.size() < (size_t)n) {
    const int k = (int)recv(s, chunk, sizeof(chunk), 0);
    if (k <= 0) return;
    body.append(chunk, (size_t)k);
  }
  body.resize((size_t)n);
  if (body[0] != '{') return answer(s, 400, "text/plain", "an action is a JSON object\n"); // (Lua parses and checks the rest)
  if (input) return answer(s, 200, "application/json", webui_input_http(body)); // (remotectl.cpp checks the rest)
  {
    std::lock_guard<std::mutex> l(g_mx);
    if (g_actions.size() >= MAX_ACTIONS) return answer(s, 503, "application/json", "{\"ok\":false,\"why\":\"busy\"}");
    if (!gid.empty()) { // (a guest's, wrapped so it can only ever be the guest's own topic; a few at a time per guest)
      if (!json_one_object(body)) return answer(s, 400, "text/plain", "an action is one JSON object\n");
      const std::string tag = "{\"topic\":\"guestweb\",\"gid\":\"" + gid + "\",\"a\":";
      size_t mine = 0;
      for (const auto &a : g_actions) if (a.first.compare(0, tag.size(), tag) == 0) ++mine;
      if (mine >= GUEST_QUEUE) return answer(s, 503, "application/json", "{\"ok\":false,\"why\":\"busy\"}");
      body = tag + body + "}";
    }
    g_actions.emplace_back(body, here);
  }
  answer(s, 202, "application/json", "{\"ok\":true}");
}

thread_local bool t_kept = false; // (a listener's socket handed to audience.cpp: client() leaves it open. rt-audience)
thread_local bool t_extra = false; // (this thread is past MAX_CLIENTS: the listening page only)
void handle(sock_t s, std::string buf, bool local)
{
  set_blocking(s, 5000);
  char chunk[4096];
  size_t end;
  while ((end = buf.find("\r\n\r\n")) == std::string::npos && buf.size() < MAX_HEAD) {
    const int k = (int)recv(s, chunk, sizeof(chunk), 0);
    if (k <= 0) return;
    buf.append(chunk, (size_t)k);
  }
  WebReq r;
  if (end == std::string::npos || !webui_parse_head(buf.substr(0, end + 4), r)) return answer(s, 400, "text/plain", "bad request\n");
  if (webui_listen_http && r.path.compare(0, 8, "/listen/") == 0) { t_kept = webui_listen_http((unsigned long long)s, r, false); return; } // (the listening page: its own allow-list and links, never the studio's token. rt-audience)
  if (t_extra) return answer(s, 503, "text/plain", "busy\n"); // (the web UI itself is full)
  std::string token, folder;
  int port;
  { std::lock_guard<std::mutex> l(g_mx); token = g_token; folder = g_folder; port = g_port; }
  bool set_cookie = false;
  // (a browser guest: /api/guest/* is theirs alone, never the studio token's; a guest link (?g=) is always theirs to redeem; the guest's own
  // files open with either. rt-browserjoin)
  std::string gid;
  const bool guest_only = r.path.compare(0, 11, "/api/guest/") == 0, redeem = r.path == "/guest.html" && !webui_param(r.query, "g").empty();
  if (guest_only || redeem || webui_auth(r, local, token, port, set_cookie) != 0) {
    set_cookie = false;
    int g;
    std::string session;
    {
      std::lock_guard<std::mutex> l(g_mx);
      g = webui_guest_auth(r, g_guests, now_s(), rand_hex(4), gid);
      if (g == 303) session = g_guests[gid].session;
      ++(g == 403 ? g_refused : g_served);
    }
    if (g == 303)
      return answer(s, 303, "text/plain", "", "Location: /guest.html\r\nSet-Cookie: ss_guest=" + session + "; Path=/; HttpOnly; SameSite=Lax\r\n");
    if (g != 0)
      return answer(s, 403, "text/plain; charset=utf-8", guest_only || redeem ? "This guest link was used already, has run out, or was ended. Ask for a new one.\n"
                                                         : local ? "Open this page from REAPER (StudioSync's Chat page: Web UI).\n"
                                                                 : "This needs the studio's link: StudioSync's Chat page, Copy phone link, on the computer in the studio.\n");
    if (r.method == "POST" && r.path == "/api/guest/upload") return upload(s, r, buf.substr(end + 4), gid);
    if (r.path == "/api/guest/events") return events(s, gid);
    if (r.path == "/api/guest/live") return guest_live(s, r, gid);
  } else { std::lock_guard<std::mutex> l(g_mx); ++g_served; }
  if (set_cookie) // (the token goes into a cookie and out of the address bar. Lax, not Strict: a Strict cookie isn't sent on the redirect of a
    // link followed from elsewhere (a chat app on a phone), so the page got 403. Every action still needs X-StudioSync. Desktop, rt)
    return answer(s, 303, "text/plain", "", "Location: " + r.path + "\r\nSet-Cookie: ss_webui=" + token + "; Path=/; Max-Age=2592000; HttpOnly; SameSite=Lax\r\n");
  if (r.method == "POST" && r.path == "/api/upload") return upload(s, r, buf.substr(end + 4));
  if (r.method == "POST") {
    const bool input = r.path == "/api/input" && gid.empty() && webui_input_http; // (remote control of a shared window: extension/remotectl.cpp. rt-share)
    if (input && (!local || proxied_req(r))) return answer(s, 403, "text/plain", "this computer only\n");
    if (!input && r.path != (gid.empty() ? "/api/action" : "/api/guest/action")) return answer(s, 404, "text/plain", "not found\n");
    return post_body(s, r, buf.substr(end + 4), gid, input, local && !proxied_req(r) && gid.empty()); // (here: this computer's own page, not the link's port, not `tailscale serve`, not a guest)
  }
  if (r.method != "GET") return answer(s, 405, "text/plain", "GET or POST\n");
  if (r.path == "/api/events") return events(s);
  if (r.path == "/api/time") { // (the link's clock, StudioSync_DirectNow's: a phone's page measures its offset against it, NTP's way. lib/phonerec.lua)
    char t[64];
    snprintf(t, sizeof(t), "{\"now\":%.6f}", direct_now());
    return answer(s, 200, "application/json", t);
  }
  if (r.path == "/api/file") return send_file(s, webui_param(r.query, "id"), header(r, "range"));
  if (r.path == "/api/mix") { // (REAPER's own mix for a screen share: this computer's pages only, never the tailnet or a proxy's)
    if (!local || !header(r, "x-forwarded-host").empty() || !header(r, "x-forwarded-for").empty() || !header(r, "x-forwarded-proto").empty())
      return answer(s, 403, "text/plain", "this computer only\n");
    return mix_stream(s);
  }
  if (r.path == "/api/state") {
    std::string snap;
    { std::lock_guard<std::mutex> l(g_mx); snap = snapshot_locked(); }
    return answer(s, 200, "application/json", snap);
  }
  std::string rel, ctype, page;
  if (!webui_file_for(r.path, rel, ctype) || !read_page(folder, rel, page)) return answer(s, 404, "text/plain", "not found\n");
  answer(s, 200, ctype.c_str(), page);
}

void client(sock_t s, std::string buf, bool local, bool extra)
{
  t_kept = false;
  t_extra = extra;
  handle(s, std::move(buf), local);
  if (!t_kept) {
#ifdef _WIN32
    shutdown(s, SD_SEND);
#else
    shutdown(s, SHUT_WR);
#endif
    close_sock(s);
  }
  std::lock_guard<std::mutex> l(g_mx);
  --g_clients;
  g_active.erase(s);
  g_cv.notify_all();
}
void spawn(sock_t s, const char *buf, size_t n, bool local)
{
  {
    std::lock_guard<std::mutex> l(g_mx);
    if (g_clients < MAX_CLIENTS + (webui_listen_http ? LISTEN_EXTRA : 0) && !g_stop) {
      ++g_clients;
      g_active.insert(s);
      std::thread(client, s, std::string(buf, n), local, g_clients > MAX_CLIENTS).detach();
      return;
    }
    ++g_refused;
  }
  set_blocking(s, 1000);
  answer(s, 503, "text/plain", "busy\n");
  close_sock(s);
}

// The direct link's listener found an HTTP request on its port (the Tailscale address): ours, with what it already read.
bool from_link(unsigned long long s, const char *buf, size_t n)
{
  if (n < 4 || (memcmp(buf, "GET ", 4) != 0 && memcmp(buf, "POST", 4) != 0)) return false;
  spawn((sock_t)s, buf, n, false);
  return true;
}

void accept_loop(sock_t ls)
{
  while (!g_stop) {
#ifdef _WIN32
    WSAPOLLFD p = { ls, POLLIN, 0 };
    const int n = WSAPoll(&p, 1, 200);
#else
    pollfd p = { ls, POLLIN, 0 };
    const int n = poll(&p, 1, 200);
#endif
    if (n <= 0 || !(p.revents & POLLIN)) continue;
    sockaddr_in from = {};
    socklen_t len = sizeof(from);
    sock_t s = accept(ls, (sockaddr *)&from, &len);
    if (s == BAD_SOCK) continue;
    direct_noinherit(s);
    const unsigned char *a = (const unsigned char *)&from.sin_addr;
    if (from.sin_family != AF_INET || a[0] != 127) { close_sock(s); continue; } // (bound to loopback: never otherwise, but checked)
    spawn(s, "", 0, true);
  }
}

void stop_listening()
{
  g_stop = true;
  if (g_lthr.joinable()) g_lthr.join();
  if (g_lsock != BAD_SOCK) { close_sock(g_lsock); g_lsock = BAD_SOCK; }
  g_stop = false;
  std::lock_guard<std::mutex> l(g_mx);
  g_listening = false;
}
} // namespace

void webui_mix_feed(const double *const *out, int nout, int len, double srate)
{
  if (g_mix_on.load(std::memory_order_relaxed) <= 0 || len <= 0 || nout <= 0 || !out || !out[0]) return;
  g_mix_sr.store(srate, std::memory_order_relaxed);
  const double *L = out[0], *R = nout > 1 && out[1] ? out[1] : out[0];
  unsigned long long w = g_mix_w.load(std::memory_order_relaxed);
  for (int k = 0; k < len; ++k, ++w) { short *d = &g_mix[(w % MIX_N) * 2]; d[0] = mix16(L[k]); d[1] = mix16(R[k]); }
  g_mix_w.store(w, std::memory_order_release);
}
int webui_mix_wanted() { return g_mix_on.load() + g_guests_live.load() + (webui_listen_count ? webui_listen_count() : 0); }

// ---- browser guests (webui.h) ------------------------------------------------------------------------------------------------------------
static bool hex_ok(const char *s, size_t lo, size_t hi)
{
  const size_t n = s ? strlen(s) : 0;
  if (n < lo || n > hi) return false;
  for (size_t i = 0; i < n; ++i) if (!((s[i] >= '0' && s[i] <= '9') || (s[i] >= 'a' && s[i] <= 'f'))) return false;
  return true;
}
int webui_guest_set(const char *gid, const char *code, int code_s, int session_s)
{
  if (!hex_ok(gid, 16, 16)) return 0;
  std::lock_guard<std::mutex> l(g_mx);
  if (!code || !*code) { g_guests.erase(gid); g_cv.notify_all(); return 1; } // (its stream ends at once, its socket within 0.1 s)
  if (!hex_ok(code, 24, 64) || code_s <= 0 || session_s <= 0) return 0;
  if (!g_guests.count(gid) && g_guests.size() >= MAX_GUESTS) return 0;
  WebGuest &g = g_guests[gid];
  g = WebGuest(); // (a new code for a gid: its old browser's session ends with it)
  g.code = code;
  g.code_until = now_s() + std::min(code_s, session_s);
  g.until = now_s() + session_s;
  g_cv.notify_all();
  return 1;
}
int webui_guest_gain(const char *gid, double gain)
{
  std::lock_guard<std::mutex> l(g_mx);
  auto it = gid ? g_guests.find(gid) : g_guests.end();
  if (it == g_guests.end() || !(gain >= 0)) return 0;
  it->second.gain = (float)std::min(gain, 4.0);
  return 1;
}
int webui_guest_public(const char *gid, int on)
{
  std::lock_guard<std::mutex> l(g_mx);
  auto it = gid ? g_guests.find(gid) : g_guests.end();
  if (it == g_guests.end()) return 0;
  it->second.pub = on != 0;
  g_cv.notify_all(); // (lib/guestweb.lua marks it right after StudioSync_WebUIGuest, before its link is shown)
  return 1;
}
int webui_public_guests_end()
{
  std::lock_guard<std::mutex> l(g_mx);
  int live = 0;
  for (auto &s : g_gslot) if (s.taken.load() == 1) { auto it = g_guests.find(s.gid); live += it != g_guests.end() && it->second.pub; }
  for (auto it = g_guests.begin(); it != g_guests.end();) { if (it->second.pub) it = g_guests.erase(it); else ++it; }
  g_cv.notify_all();
  return live;
}
int webui_public_guest(unsigned long long sv, const WebReq &r, const std::string &rest)
{
  const sock_t s = (sock_t)sv;
  std::string gid, session, folder, snap;
  int a;
  {
    std::lock_guard<std::mutex> l(g_mx);
    folder = g_folder;
    a = webui_guest_auth(r, g_guests, now_s(), rand_hex(4), gid, true);
    if (a == 303) session = g_guests[gid].session;
    if (a == 303 || (a == 0 && r.path == "/api/guest/redeem")) snap = snapshot_locked(-1, "guest-" + gid); // (the page starts from what its stream would say first)
    ++(a == 403 ? g_refused : g_served);
  }
  if (a == 403) { answer(s, 403, "text/plain; charset=utf-8", "This guest link was used already, has run out, or was ended. Ask for a new one.\n"); return 403; }
  if (!snap.empty()) { // (redeemed on Join: the cookie only over https, as Funnel is; or already this guest's: nothing new)
    answer(s, 200, "application/json", snap, a == 303 ? "Set-Cookie: ss_pguest=" + session + "; Path=/; Secure; HttpOnly; SameSite=Lax\r\n" : "");
    return 200;
  }
  if (r.method == "POST" && r.path == "/api/guest/upload") { upload(s, r, rest, gid); return 200; }
  if (r.method == "POST") { post_body(s, r, rest, gid, false, false); return 202; } // (/api/guest/action: webui_guest_path lets no other POST through)
  if (r.path == "/api/guest/events" || r.path == "/api/guest/live") {
    {
      std::lock_guard<std::mutex> l(g_mx);
      if (g_pub_long[gid] >= PUB_LONG) { answer(s, 429, "text/plain", "this guest has a page open already\n"); return 429; }
      ++g_pub_long[gid];
    }
    struct Done { std::string g; ~Done() { std::lock_guard<std::mutex> l(g_mx); if (--g_pub_long[g] <= 0) g_pub_long.erase(g); } } done{ gid };
    if (r.path == "/api/guest/events") events(s, gid);
    else guest_live(s, r, gid);
    return 200;
  }
  std::string rel, ctype, page;
  if (!webui_file_for(r.path, rel, ctype) || !read_page(folder, rel, page)) { answer(s, 404, "text/plain", "not found\n"); return 404; }
  answer(s, 200, ctype.c_str(), page);
  return 200;
}
void webui_guest_audio(double *const *out, int nout, int len, double srate)
{
  // (listeners: the session mix with the guests in it, rt-audience; rt-p11 moved it after them, they were left out)
  auto listen = [&]() { if (webui_listen_feed && len > 0 && nout > 0 && out && out[0]) webui_listen_feed(out[0], nout > 1 && out[1] ? out[1] : out[0], len, srate); };
  if (g_guests_live.load(std::memory_order_relaxed) <= 0 || len <= 0 || nout <= 0 || !out || !out[0]) { g_talk_n = 0; listen(); return; }
  const int n = std::min(len, 8192); // (guests are heard in the first 8192 frames of a block: every real one)
  bool heard[GUEST_LIVE] = {};
  for (int s = 0; s < GUEST_LIVE; ++s) { // (each guest's block, read at its drift's rate)
    GuestSlot &g = g_gslot[s];
    if (g.taken.load(std::memory_order_acquire) != 1) continue;
    const unsigned long long gw = g.w.load(std::memory_order_acquire);
    unsigned long long gr = g.r.load(std::memory_order_relaxed);
    double size = g.size.load(std::memory_order_relaxed);
    { // (a ring that ran dry, and the sound is back: a bigger ring, the hold that did it and a step when that was longer. 20 ms an
      // underrun was 30 dropouts on the way to a 0.7 s hold)
      const double gap = g.gap.exchange(0, std::memory_order_relaxed);
      if (g.dry && gap > 0) {
        if (gap < GUP_HOLD_MAX) { size = std::min(GUP_MAX, std::max(size, gap) + GUP_GROW); g.size.store(size, std::memory_order_relaxed); }
        g.dry = false;
      }
    }
    const double target = srate * size;
    double have = (double)(gw - gr) - g.frac;
    if (!g.playing.load(std::memory_order_relaxed)) {
      if (have < target + n) continue; // (filling up first: a little buffer against the network's jitter)
      g.playing.store(true, std::memory_order_relaxed);
      gr = gw - (unsigned long long)(target + n); g.frac = 0; have = target + n; // (it starts at its size: a burst's pile is skipped in the silence, not played off sharp)
      g.fresh = 0;
      g.pace.again();
    }
    // (and for its first second, the rest of that burst; later, past GUP_OVER: a burst after a stall, counted)
    const bool fresh = g.fresh < 1 && have > target + srate * GFRESH_OVER;
    if (fresh || have > target + srate * GUP_OVER) {
      gr = gw - (unsigned long long)target; g.frac = 0; have = target; g.pace.again();
      if (!fresh) g.drops.fetch_add(1, std::memory_order_relaxed);
    }
    g.fresh += n / srate;
    if (have < n * (1 + GPACE_R + GPACE_P) + 3) { // (ran dry: a bigger ring from here; one that follows a shrink means that size was the edge)
      g.playing.store(false, std::memory_order_relaxed); g.under.fetch_add(1, std::memory_order_relaxed);
      if (g.shrunk < g.need) g.need = std::min(GUP_NEED_MAX, g.need * 2);
      g.calm = 0; g.dry = true;
      continue;
    }
    g.calm += n / srate; g.shrunk += n / srate;
    if (g.calm > g.need && size > GUP_TARGET) { g.size.store(std::max(GUP_TARGET, size - GUP_SHRINK), std::memory_order_relaxed); g.calm = 0; g.shrunk = 0; } // (gpace reads the 10 ms off)
    const double rate = g.pace.step(have / srate, size, n / srate, now_s() - g.arr.load(std::memory_order_relaxed));
    const float gain = g.gain.load(std::memory_order_relaxed);
    float pk = 0;
    double p = g.frac;
    for (int k = 0; k < n; ++k, p += rate) {
      const unsigned long long i = (unsigned long long)p, b = gr + i; // (b - 1 wraps to the ring's end at the very start: silence there)
      const float v = hermite4(g.ring[(b - 1) % GUP_N], g.ring[b % GUP_N], g.ring[(b + 1) % GUP_N], g.ring[(b + 2) % GUP_N], (float)(p - (double)i)) * gain;
      pk = std::max(pk, std::fabs(v));
      g_gv[s][k] = v;
    }
    const unsigned long long adv = (unsigned long long)p;
    g.frac = p - (double)adv;
    g.r.store(gr + adv, std::memory_order_release);
    g.peak.store(std::max(pk, g.peak.load(std::memory_order_relaxed) * 0.97f), std::memory_order_relaxed); // (a meter: falls ~30 dB in 0.2 s at 128-frame blocks)
    heard[s] = true;
  }
  g_gmix_sr.store(srate, std::memory_order_relaxed);
  unsigned long long w = g_gmix_w.load(std::memory_order_relaxed);
  const unsigned q = g_gstamp_seq.load(std::memory_order_relaxed);
  g_gstamp_seq.store(q + 1, std::memory_order_relaxed);
  std::atomic_thread_fence(std::memory_order_release);
  g_gstamp_w.store(w, std::memory_order_relaxed);
  g_gstamp_t.store(direct_now(), std::memory_order_relaxed);
  g_gstamp_pos.store(g_gpre_pos.load(std::memory_order_relaxed), std::memory_order_relaxed);
  g_gstamp_play.store(g_gpre_play.load(std::memory_order_relaxed), std::memory_order_relaxed);
  g_gstamp_seq.store(q + 2, std::memory_order_release);
  double *L = out[0], *R = nout > 1 && out[1] ? out[1] : nullptr;
  const unsigned long long w0 = w;
  for (int k = 0; k < len; ++k, ++w) { short *d = &g_gmix[(w % GMIX_N) * 2]; d[0] = mix16(L[k]); d[1] = mix16(R ? R[k] : L[k]); }
  for (int s = 0; s < GUEST_LIVE; ++s) // (each slot's others, written before the frames are published: a sender reads both together)
    for (int k = 0; k < len; ++k) {
      float o = 0;
      if (k < n) for (int j = 0; j < GUEST_LIVE; ++j) if (j != s && heard[j]) o += g_gv[j][k];
      g_gslot[s].oth[(w0 + (unsigned long long)k) % GMIX_N] = mix16(o);
    }
  g_gmix_w.store(w, std::memory_order_release);
  std::fill(g_talk, g_talk + n, 0.f);
  g_talk_n = n;
  for (int s = 0; s < GUEST_LIVE; ++s) {
    if (!heard[s]) continue;
    for (int k = 0; k < n; ++k) {
      const float v = g_gv[s][k];
      L[k] += v;
      if (R) R[k] += v;
      g_talk[k] += v;
    }
  }
  listen();
}
void webui_guest_pre(double pos, bool playing)
{
  g_gpre_pos.store(pos, std::memory_order_relaxed);
  g_gpre_play.store(playing, std::memory_order_relaxed);
}
void webui_guest_talk(float *const *ch, int nch, int len)
{
  const int n = std::min(len, g_talk_n);
  for (int c = 0; c < std::min(nch, 2); ++c)
    if (ch && ch[c]) for (int k = 0; k < n; ++k) ch[c][k] += g_talk[k];
}

// ---- the core's functions --------------------------------------------------------------------------------------------------------------
int webui_start(const char *folder, const char *secret, int port, const char *bind_ip)
{
#ifdef _WIN32
  if (!g_wsa) { WSADATA w; g_wsa = WSAStartup(MAKEWORD(2, 2), &w) == 0; }
#endif
  if (port <= 0) port = DIRECT_PORT;
  const std::string ip = bind_ip && *bind_ip ? bind_ip : "127.0.0.1";
  {
    std::lock_guard<std::mutex> l(g_mx);
    g_folder = folder ? folder : "";
    g_token = webui_token(secret ? secret : "");
    if (g_listening && g_port == port && g_bind == ip) return 1;
  }
  stop_listening();
  direct_set_http_handler(from_link); // (the link's port: phones on Tailscale. Only once a folder and token are here)
  std::string why;
  sock_t s = socket(AF_INET, SOCK_STREAM, 0);
  bool ok = s != BAD_SOCK;
  if (ok) {
    direct_noinherit(s);
#ifndef _WIN32
    int one = 1;
    setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
#endif
    sockaddr_in a = {};
    a.sin_family = AF_INET;
    a.sin_port = htons((unsigned short)port);
    inet_pton(AF_INET, ip.c_str(), &a.sin_addr);
    ok = bind(s, (sockaddr *)&a, sizeof(a)) == 0 && listen(s, 128) == 0; // (16 until a crowd of listeners joined at once. rt-audience)
    if (!ok) { close_sock(s); why = "can't listen on " + ip + ":" + std::to_string(port) + " (another REAPER, or something else, has it)"; }
  } else why = "no socket";
  if (ok) { g_lsock = s; g_lthr = std::thread(accept_loop, s); }
  std::lock_guard<std::mutex> l(g_mx);
  g_listening = ok;
  g_port = port;
  g_bind = ip;
  g_err = why;
  return ok ? 1 : 0;
}

void webui_publish(const char *topic, const char *json)
{
  if (!topic_ok(topic) || !json || !*json || strlen(json) > MAX_TOPIC) return;
  std::lock_guard<std::mutex> l(g_mx);
  g_engine_at = now_s();
  std::string &t = g_topics[topic];
  if (t == json) return;
  t = json;
  g_topic_ver[topic] = ++g_ver;
  g_cv.notify_all();
}

const char *webui_poll()
{
  std::lock_guard<std::mutex> l(g_mx);
  const bool was = now_s() - g_engine_at < 5;
  g_engine_at = now_s();
  if (!was) g_cv.notify_all(); // (the pages say at once that Live sync is back)
  g_poll_out.clear();
  g_poll_here = false;
  if (!g_actions.empty()) { g_poll_out = g_actions.front().first; g_poll_here = g_actions.front().second; g_actions.pop_front(); }
  return g_poll_out.c_str();
}
int webui_poll_here() { std::lock_guard<std::mutex> l(g_mx); return g_poll_here ? 1 : 0; }

const char *webui_status()
{
  std::lock_guard<std::mutex> l(g_mx);
  std::string o = std::string("{\"listening\":") + (g_listening ? "true" : "false") + ",\"bind\":";
  json_str(o, g_bind);
  o += ",\"port\":" + std::to_string(g_port) + ",\"error\":";
  json_str(o, g_err);
  o += ",\"token\":";
  json_str(o, g_token);
  o += ",\"clients\":" + std::to_string(g_clients) + ",\"served\":" + std::to_string(g_served) + ",\"refused\":" + std::to_string(g_refused);
  { // (the session mix's newest block: its link-clock stamp and play position, read before REAPER processed it. lib/guestweb.lua, rt-l7fix)
    double t = 0, pos = 0;
    bool play = false;
    for (int i = 0; i < 100; ++i) {
      const unsigned q = g_gstamp_seq.load(std::memory_order_acquire);
      t = g_gstamp_t.load(std::memory_order_relaxed); pos = g_gstamp_pos.load(std::memory_order_relaxed); play = g_gstamp_play.load(std::memory_order_relaxed);
      std::atomic_thread_fence(std::memory_order_acquire);
      if (!(q & 1) && q == g_gstamp_seq.load(std::memory_order_relaxed)) break;
      t = 0;
    }
    char b[128];
    if (t > 0) { snprintf(b, sizeof(b), ",\"gblock\":{\"t\":%.6f,\"pos\":%.6f,\"play\":%s}", t, pos, play ? "true" : "false"); o += b; }
  }
  // (browser guests: redeemed, live on the socket, their peak since the last ask, underruns and drops. rt-browserjoin)
  o += ",\"guests\":{";
  bool first = true;
  for (const auto &g : g_guests) {
    if (!first) o += ',';
    first = false;
    json_str(o, g.first);
    o += std::string(":{\"redeemed\":") + (g.second.code.empty() ? "true" : "false") + ",\"on\":" + (now_s() < g.second.until ? "true" : "false");
    if (g.second.pub) o += ",\"pub\":true";
    for (auto &sl : g_gslot) {
      if (sl.taken.load(std::memory_order_acquire) != 1 || g.first != sl.gid) continue;
      char b[160];
      snprintf(b, sizeof(b), ",\"live\":true,\"peak\":%.4f,\"under\":%lld,\"drops\":%lld,\"size\":%.2f", sl.peak.load(), sl.under.load(), sl.drops.load(), sl.size.load());
      o += b;
    }
    o += '}';
  }
  o += "}}";
  g_status_out = o;
  return g_status_out.c_str();
}

int webui_save_upload(const char *id, const char *path)
{
  if (!id || !path || !*path) return 0;
  std::string data, spool;
  size_t size = 0;
  {
    std::lock_guard<std::mutex> l(g_mx);
    auto it = g_uploads.find(id);
    if (it == g_uploads.end()) return 0;
    size = it->second.size;
    if (!it->second.spool.empty()) spool = it->second.spool; // (the file stays where it is until it's been moved)
    else data.swap(it->second.data);
  }
  bool ok;
  if (!spool.empty()) {
    ok = move_file(spool, path);
  } else {
    FILE *f = open_wb(path);
    ok = f && fwrite(data.data(), 1, data.size(), f) == data.size();
    if (f && fclose(f) != 0) ok = false;
  }
  std::lock_guard<std::mutex> l(g_mx);
  auto it = g_uploads.find(id);
  if (!ok) { if (it != g_uploads.end() && spool.empty()) it->second.data.swap(data); return -1; } // (kept for another try: the take isn't lost to a full disk)
  if (it != g_uploads.end()) g_uploads.erase(it); // (its spool file is where Lua asked: nothing left to remove)
  g_upload_order.erase(std::remove(g_upload_order.begin(), g_upload_order.end(), std::string(id)), g_upload_order.end());
  g_guest_uploads.erase(std::remove(g_guest_uploads.begin(), g_guest_uploads.end(), std::string(id)), g_guest_uploads.end());
  return size > 0x7fffffff ? 0x7fffffff : (int)size;
}

const char *webui_upload_hash(const char *id)
{
  static std::string r;
  std::lock_guard<std::mutex> l(g_mx);
  auto it = id ? g_uploads.find(id) : g_uploads.end();
  r = it == g_uploads.end() ? "" : it->second.sha;
  return r.c_str();
}

int webui_offer(const char *id, const char *path)
{
  const std::string i = id ? id : "";
  if (i.empty() || i.size() > 32 || i.find_first_not_of("0123456789abcdef") != std::string::npos) return 0;
  std::lock_guard<std::mutex> l(g_mx);
  if (!path || !*path) { g_offers.erase(i); return 1; }
  if (g_offers.size() >= MAX_OFFERS && !g_offers.count(i)) return 0;
  g_offers[i] = path;
  return 1;
}

void webui_shutdown()
{
  direct_set_http_handler(nullptr);
  stop_listening();
  if (webui_listen_stop) webui_listen_stop(); // (its listeners and public port: rt-audience)
  {
    std::unique_lock<std::mutex> l(g_mx);
    g_stop = true;
    for (sock_t s : g_active) {
#ifdef _WIN32
      shutdown(s, SD_BOTH);
#else
      shutdown(s, SHUT_RDWR);
#endif
    }
    g_cv.notify_all();
    g_cv.wait_for(l, std::chrono::seconds(3), [] { return g_clients == 0; }); // (their code is in this library: gone before it unloads)
    g_stop = false;
    g_topics.clear();
    g_topic_ver.clear();
    g_actions.clear();
    for (auto &u : g_uploads) if (!u.second.spool.empty()) remove_file(u.second.spool);
    g_uploads.clear();
    g_upload_order.clear();
    g_offers.clear();
    g_guests.clear();
    g_guest_uploads.clear();
  }
#ifdef _WIN32
  if (g_wsa) { WSACleanup(); g_wsa = false; }
#endif
}

// ---- ReaScript: reaper.StudioSync_WebUI* -----------------------------------------------------------------------------------------------
#ifndef WEBUI_STANDALONE
#include "reaper_plugin.h"
void audience_register(reaper_plugin_info_t *rec); // (extension/audience.cpp)
static int api_start(const char *folder, const char *secret, int port) { return webui_start(folder, secret, port, ""); }
static void api_publish(const char *topic, const char *json) { webui_publish(topic, json); }
static const char *api_poll() { return webui_poll(); }
static const char *api_status() { return webui_status(); }
static int api_poll_here() { return webui_poll_here(); }
static int api_save_upload(const char *id, const char *path) { return webui_save_upload(id, path); }
static const char *api_upload_hash(const char *id) { return webui_upload_hash(id); }
static int api_offer(const char *id, const char *path) { return webui_offer(id, path); }
static int api_guest(const char *gid, const char *code, int code_s, int session_s) { return webui_guest_set(gid, code, code_s, session_s); }
static int api_guest_gain(const char *gid, double gain) { return webui_guest_gain(gid, gain); }
static int api_guest_public(const char *gid, int on) { return webui_guest_public(gid, on); }
#define S_(i) (n > (i) ? (const char *)a[i] : nullptr)
static void *va_guest(void **a, int n) { return n < 4 ? nullptr : (void *)(INT_PTR)api_guest(S_(0), S_(1), (int)(INT_PTR)a[2], (int)(INT_PTR)a[3]); }
static void *va_guest_public(void **a, int n) { return n < 2 ? nullptr : (void *)(INT_PTR)api_guest_public(S_(0), (int)(INT_PTR)a[1]); }
static void *va_guest_gain(void **a, int n) { return n < 2 || !a[1] ? nullptr : (void *)(INT_PTR)api_guest_gain(S_(0), *(double *)a[1]); } // (a double comes as a pointer)
static void *va_save_upload(void **a, int n) { return (void *)(INT_PTR)api_save_upload(S_(0), S_(1)); }
static void *va_upload_hash(void **a, int n) { return (void *)api_upload_hash(S_(0)); }
static void *va_offer(void **a, int n) { return (void *)(INT_PTR)api_offer(S_(0), S_(1)); }
static void *va_start_(void **a, int n) { return (void *)(INT_PTR)api_start(S_(0), S_(1), n > 2 ? (int)(INT_PTR)a[2] : 0); }
static void *va_publish(void **a, int n) { api_publish(S_(0), S_(1)); return nullptr; }
static void *va_poll(void **, int) { return (void *)api_poll(); }
static void *va_status(void **, int) { return (void *)api_status(); }
static void *va_poll_here(void **, int) { return (void *)(INT_PTR)api_poll_here(); }
#undef S_

void webui_register(reaper_plugin_info_t *rec)
{
  static const struct { const char *name; void *fn, *va; const char *def; } fns[] = {
    { "StudioSync_WebUIStart", (void *)api_start, (void *)va_start_,
      "int\0const char*,const char*,int\0folder,secret,port\0"
      "StudioSync's web UI: serve the pages in `folder` on 127.0.0.1:port (0: 47281), and to the studio's devices on the direct link's port "
      "with the token derived from `secret`. Returns 1 when listening." },
    { "StudioSync_WebUIPublish", (void *)api_publish, (void *)va_publish,
      "void\0const char*,const char*\0topic,json\0The latest state of a topic (presence, chat...) for the web UI's pages, as JSON." },
    { "StudioSync_WebUIPoll", (void *)api_poll, (void *)va_poll,
      "const char*\0\0\0The oldest action the web UI's pages sent (a JSON object), or \"\". Each is handed out once." },
    { "StudioSync_WebUIPollHere", (void *)api_poll_here, (void *)va_poll_here,
      "int\0\0\0Whether the action StudioSync_WebUIPoll handed out last came from a page on this computer (1), not a phone or another "
      "device on the studio's link or through `tailscale serve` (0). lib/ai.lua: a yes for an AI run." },
    { "StudioSync_WebUIStatus", (void *)api_status, (void *)va_status,
      "const char*\0\0\0The web UI server's state, as JSON: listening, bind, port, error, token, clients, served, refused, guests "
      "({ gid: { redeemed, on, pub, live, peak, under, drops } })." },
    { "StudioSync_WebUISaveUpload", (void *)api_save_upload, (void *)va_save_upload,
      "int\0const char*,const char*\0id,path\0"
      "A take a page uploaded (POST /api/upload's id), written to `path` and let go. Returns its bytes; 0 no such upload; -1 couldn't write "
      "(it's kept for another try)." },
    { "StudioSync_WebUIUploadHash", (void *)api_upload_hash, (void *)va_upload_hash,
      "const char*\0const char*\0id\0"
      "The SHA-256 (64 lower-case hex digits, StudioSync_FileHash's definition: a text file's CR LF as LF) of an upload still held (POST /api/upload's id), "
      "worked out as it arrived by the thread that received it; \"\" when there is no such upload. Ask before StudioSync_WebUISaveUpload lets it go." },
    { "StudioSync_WebUIOffer", (void *)api_offer, (void *)va_offer,
      "int\0const char*,const char*\0id,path\0"
      "Lets the pages download the file at `path` as GET /api/file?id=<id> (id: up to 32 lower-case hex characters; 64 files at most). "
      "An empty path withdraws it. Returns 1, or 0 for a bad id or too many." },
    { "StudioSync_WebUIGuest", (void *)api_guest, (void *)va_guest,
      "int\0const char*,const char*,int,int\0gid,code,code_seconds,session_seconds\0"
      "A browser guest (lib/guestweb.lua): gid (16 lower-case hex) may join once with `code` (24-64 lower-case hex, as /guest.html?g=<code>) "
      "within code_seconds; the session it opens ends session_seconds from now. code \"\": the guest is ended at once (kicked). Their page, "
      "event stream (topic guest-<gid> only), live audio socket, actions (topic guestweb) and uploads (ids starting with gid) are theirs alone; "
      "StudioSync_WebUIStatus's guests say how each goes. Returns 1, or 0 for a bad gid or code or more than 8 guests." },
    { "StudioSync_WebUIGuestGain", (void *)api_guest_gain, (void *)va_guest_gain,
      "int\0const char*,double\0gid,gain\0A browser guest's level (linear, 0-4) in what this computer hears and sends on. Returns 1 when that guest is known." },
    { "StudioSync_WebUIGuestPublic", (void *)api_guest_public, (void *)va_guest_public,
      "int\0const char*,int\0gid,public\0"
      "A browser guest made public (1; lib/guestweb.lua, rt-guestnet): their link opens only on Live to an audience's public port (Tailscale "
      "Funnel), redeemed by the page's Join (POST), never by opening it, with a Secure cookie; never on the tailnet port. 0: tailnet only again. "
      "The public port closing ends every public guest. Returns 1 when that guest is known." },
  };
  char key[96];
  for (const auto &f : fns) {
    snprintf(key, sizeof(key), "API_%s", f.name); rec->Register(key, f.fn);
    snprintf(key, sizeof(key), "APIdef_%s", f.name); rec->Register(key, (void *)f.def);
    snprintf(key, sizeof(key), "APIvararg_%s", f.name); rec->Register(key, f.va);
  }
  audience_register(rec); // (reaper.StudioSync_Audience*: lib/audience.lua. rt-audience)
  rec->Register("atexit", (void *)webui_shutdown); // (REAPER quitting: client threads end while everything's still there)
}
#endif

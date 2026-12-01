// The web UI server (extension/webui.cpp) without REAPER: request parsing, the path rule, the token and who gets in; then live, the
// loopback listener and the direct link's port handing HTTP over (token, cookie, X-StudioSync on POST), state, the event stream and actions.
// Build and run: tests\build_webui_test.cmd (macOS/Linux: the line in it). GPL-3.0-or-later.
#ifdef _WIN32
#define NOMINMAX
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <direct.h>
#define mkdir_(p) _mkdir(p)
#else
#include <arpa/inet.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>
#define closesocket close
#define mkdir_(p) mkdir(p, 0755)
#endif
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <vector>
#include "../extension/direct.h"
#include "../extension/webui.h"

static int fails = 0;
#define CHECK(c, what) do { if (c) printf("ok   %s\n", what); else { printf("FAIL %s\n", what); ++fails; } } while (0)

static int dial(int port)
{
  int s = (int)socket(AF_INET, SOCK_STREAM, 0);
  sockaddr_in a = {}; a.sin_family = AF_INET; a.sin_port = htons((unsigned short)port); inet_pton(AF_INET, "127.0.0.1", &a.sin_addr);
  if (connect(s, (sockaddr *)&a, sizeof a) != 0) { closesocket(s); return -1; }
#ifdef _WIN32
  DWORD t = 3000; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, (const char *)&t, sizeof t);
#else
  timeval tv = { 3, 0 }; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
#endif
  return s;
}
// One request -> the whole answer (the server closes after it). "" when it couldn't connect.
static std::string ask(int port, const std::string &req)
{
  const int s = dial(port);
  if (s < 0) return "";
  send(s, req.data(), (int)req.size(), 0);
  std::string out;
  char b[4096];
  int k;
  while ((k = recv(s, b, sizeof b, 0)) > 0) out.append(b, (size_t)k);
  closesocket(s);
  return out;
}
static std::string get(int port, const std::string &path, const std::string &host, const std::string &extra = "")
{
  return ask(port, "GET " + path + " HTTP/1.1\r\nHost: " + host + "\r\n" + extra + "\r\n");
}
static int code(const std::string &resp) { return resp.size() > 12 ? atoi(resp.c_str() + 9) : -1; }
static std::string body(const std::string &resp) { const size_t e = resp.find("\r\n\r\n"); return e == std::string::npos ? "" : resp.substr(e + 4); }
static void spit(const std::string &p, const std::string &s) { FILE *f = fopen(p.c_str(), "wb"); fwrite(s.data(), 1, s.size(), f); fclose(f); }
static void sleep_ms(int ms) { std::this_thread::sleep_for(std::chrono::milliseconds(ms)); }

static void pure_tests()
{
  WebReq r;
  CHECK(webui_parse_head("GET /app.js?x=1&t=abc HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nCookie:  a=b; ss_webui=zz \r\n\r\n", r) && r.method == "GET" &&
        r.path == "/app.js" && r.query == "x=1&t=abc" && r.headers["host"] == "127.0.0.1:47281" && r.headers["cookie"] == "a=b; ss_webui=zz",
        "a request line and headers (names lower-cased, values trimmed)");
  CHECK(!webui_parse_head("GET / HTTP/2\r\n\r\n", r) && !webui_parse_head("GET  / HTTP/1.1\r\n\r\n", r) && !webui_parse_head("GET x HTTP/1.1\r\n\r\n", r) &&
        !webui_parse_head("get / HTTP/1.1\r\n\r\n", r) && !webui_parse_head("GET / HTTP/1.1\r\nno colon\r\n\r\n", r) &&
        !webui_parse_head("GET /a\x01 HTTP/1.1\r\n\r\n", r) && !webui_parse_head("GET / HTTP/1.1", r), "malformed requests refused");
  std::string rel, ct;
  CHECK(webui_file_for("/", rel, ct) && rel == "index.html" && ct.find("text/html") == 0, "/ is index.html");
  CHECK(webui_file_for("/app.js", rel, ct) && rel == "app.js" && ct.find("javascript") != std::string::npos &&
        webui_file_for("/img/icon.svg", rel, ct) && rel == "img/icon.svg", "files and subfolders, typed");
  const char *bad[] = { "/../secret.txt", "/a/../b.js", "/.git/config", "/a//b.js", "/img/", "/x.exe", "/noext", "/a%2e%2e/b.js", "/a\\b.js",
                        "/con.html", "/CON", "/aux.js", "/lpt1.txt", "/a/nul.css", "/C:/x.js", "" };
  bool all = true;
  for (const char *p : bad) if (webui_file_for(p, rel, ct)) { printf("     let through: %s\n", p); all = false; }
  CHECK(all, "outside the folder, hidden files, device names, unknown types: refused");
  const std::string tok = webui_token("s3cret");
  CHECK(tok.size() == 32 && tok.find_first_not_of("0123456789abcdef") == std::string::npos && tok == webui_token("s3cret") &&
        tok != webui_token("s3cret2") && webui_token("").empty(), "the token: 32 hex, from the secret alone, none without one");
  CHECK(webui_param("a=1&t=xyz&tt=2", "t") == "xyz" && webui_param("tt=2", "t") == "" && webui_param("", "t") == "", "query parameters");
  CHECK(webui_cookie("a=b; ss_webui=zz", "ss_webui") == "zz" && webui_cookie("xss_webui=zz", "ss_webui") == "", "cookies");

  auto req = [](const char *head) { WebReq w; webui_parse_head(head, w); return w; };
  bool sc = false;
  const int P = 47281;
  CHECK(webui_auth(req("GET / HTTP/1.1\r\nHost: 127.0.0.1:47281\r\n\r\n"), true, tok, P, sc) == 0 && !sc &&
        webui_auth(req("GET / HTTP/1.1\r\nHost: localhost:47281\r\n\r\n"), true, "", P, sc) == 0, "this computer: in without a token");
  CHECK(webui_auth(req("GET / HTTP/1.1\r\nHost: evil.example:47281\r\n\r\n"), true, tok, P, sc) == 403 &&
        webui_auth(req("GET / HTTP/1.1\r\nHost: 127.0.0.1:9\r\n\r\n"), true, tok, P, sc) == 403 &&
        webui_auth(req("GET / HTTP/1.1\r\n\r\n"), true, tok, P, sc) == 403, "this computer, but another name for it (DNS rebinding): no");
  CHECK(webui_auth(req("POST /api/action HTTP/1.1\r\nHost: 127.0.0.1:47281\r\n\r\n"), true, tok, P, sc) == 403 &&
        webui_auth(req("POST /api/action HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-StudioSync: 1\r\n\r\n"), true, tok, P, sc) == 0,
        "a POST needs X-StudioSync (a form elsewhere can't send it)");
  CHECK(webui_auth(req("POST /api/action HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-StudioSync: 1\r\nOrigin: http://evil.example\r\n\r\n"), true, tok, P, sc) == 403 &&
        webui_auth(req("POST /api/action HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-StudioSync: 1\r\nOrigin: http://127.0.0.1:47281\r\n\r\n"), true, tok, P, sc) == 0,
        "another site's Origin: no; our own: yes");
  CHECK(webui_auth(req("GET / HTTP/1.1\r\nHost: pc.ts.net:47281\r\n\r\n"), false, tok, P, sc) == 403, "from the tailnet without a token: no");
  CHECK(webui_auth(req(("GET /?t=" + tok + " HTTP/1.1\r\nHost: pc.ts.net:47281\r\n\r\n").c_str()), false, tok, P, sc) == 0 && sc,
        "the token as ?t=: in, and a cookie set");
  CHECK(webui_auth(req("GET /?t=00000000000000000000000000000000 HTTP/1.1\r\nHost: pc.ts.net:47281\r\n\r\n"), false, tok, P, sc) == 403 &&
        webui_auth(req("GET /?t=0 HTTP/1.1\r\nHost: pc.ts.net:47281\r\n\r\n"), false, tok, P, sc) == 403, "a wrong token: no");
  CHECK(webui_auth(req(("GET /api/state HTTP/1.1\r\nHost: pc.ts.net:47281\r\nCookie: ss_webui=" + tok + "\r\n\r\n").c_str()), false, tok, P, sc) == 0 && !sc,
        "the cookie: in");
  CHECK(webui_auth(req(("GET / HTTP/1.1\r\nHost: pc.ts.net:47281\r\nCookie: ss_webui=" + tok + "\r\n\r\n").c_str()), false, "", P, sc) == 403,
        "a studio with no secret: nobody from outside");
  // `tailscale serve` on this computer (the https address a phone's microphone needs): loopback, but from the tailnet, so the token's rules
  const char *fw = "Host: pc.ts.net:8443\r\nX-Forwarded-Host: pc.ts.net:8443\r\nX-Forwarded-Proto: https\r\nX-Forwarded-For: 100.64.0.9\r\n";
  CHECK(webui_auth(req((std::string("GET / HTTP/1.1\r\n") + fw + "\r\n").c_str()), true, tok, P, sc) == 403 &&
        webui_auth(req("GET / HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-Forwarded-For: 100.64.0.9\r\n\r\n"), true, tok, P, sc) == 403,
        "through the proxy without a token: no (even naming 127.0.0.1)");
  CHECK(webui_auth(req(("GET /record.html?t=" + tok + " HTTP/1.1\r\n" + fw + "\r\n").c_str()), true, tok, P, sc) == 0 && sc,
        "through the proxy with the token: in");
  CHECK(webui_auth(req(("POST /api/upload HTTP/1.1\r\n" + std::string(fw) + "X-StudioSync: 1\r\nOrigin: https://pc.ts.net:8443\r\nCookie: ss_webui=" + tok + "\r\n\r\n").c_str()), true, tok, P, sc) == 0 &&
        webui_auth(req(("POST /api/upload HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-Forwarded-Host: pc.ts.net:8443\r\nX-StudioSync: 1\r\nOrigin: https://pc.ts.net:8443\r\nCookie: ss_webui=" + tok + "\r\n\r\n").c_str()), true, tok, P, sc) == 0,
        "its https:// Origin: yes (Host kept, or rewritten with X-Forwarded-Host)");
  CHECK(webui_auth(req(("POST /api/upload HTTP/1.1\r\n" + std::string(fw) + "X-StudioSync: 1\r\nOrigin: https://evil.example\r\nCookie: ss_webui=" + tok + "\r\n\r\n").c_str()), true, tok, P, sc) == 403,
        "another site's https:// Origin: no");
}

// ---- browser guests (rt-browserjoin) ---------------------------------------------------------------------------------------------------
static void guest_pure_tests()
{
  CHECK(webui_ws_accept("dGhlIHNhbXBsZSBub25jZQ==") == "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=", "RFC 6455's example handshake answer");
  CHECK(webui_guest_path("GET", "/guest.html") && webui_guest_path("GET", "/api/guest/live") && webui_guest_path("POST", "/api/guest/action") &&
        webui_guest_path("POST", "/api/guest/upload") && webui_guest_path("GET", "/style.css"), "a guest's own paths");
  CHECK(!webui_guest_path("GET", "/") && !webui_guest_path("GET", "/api/state") && !webui_guest_path("GET", "/api/events") &&
        !webui_guest_path("GET", "/api/file") && !webui_guest_path("GET", "/api/mix") && !webui_guest_path("GET", "/api/time") &&
        !webui_guest_path("POST", "/api/action") && !webui_guest_path("POST", "/api/upload") && !webui_guest_path("GET", "/record.html") &&
        !webui_guest_path("POST", "/guest.html") && !webui_guest_path("GET", "/api/guest/action"), "and nothing else: no topics, files, mix or the host's API");
  std::map<std::string, WebGuest> gs;
  WebGuest g;
  g.code = "0123456789abcdef01234567"; g.code_until = 100; g.until = 1000;
  gs["aaaaaaaaaaaaaaaa"] = g;
  const std::string fresh(32, 'f');
  auto req = [](const std::string &head) { WebReq r; webui_parse_head(head, r); return r; };
  std::string gid;
  CHECK(webui_guest_auth(req("GET /guest.html?g=0123456789abcdef01234567 HTTP/1.1\r\nHost: pc:47281\r\nOrigin: http://evil.example\r\n\r\n"), gs, 10, fresh, gid) == 403,
        "a code asked for from another site: refused");
  CHECK(webui_guest_auth(req("GET /guest.html?g=0123456789abcdef01234568 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 10, fresh, gid) == 403, "a wrong code: refused");
  CHECK(webui_guest_auth(req("GET /guest.js?g=0123456789abcdef01234567 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 10, fresh, gid) == 403, "a code only redeems on guest.html");
  CHECK(webui_guest_auth(req("GET /guest.html?g=0123456789abcdef01234567 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 200, fresh, gid) == 403, "a code past its time: refused");
  CHECK(webui_guest_auth(req("GET /guest.html?g=0123456789abcdef01234567 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 10, fresh, gid) == 303 &&
        gid == "aaaaaaaaaaaaaaaa" && gs[gid].session == fresh && gs[gid].code.empty(), "the right code in time: redeemed, a session");
  CHECK(webui_guest_auth(req("GET /guest.html?g=0123456789abcdef01234567 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 11, std::string(32, 'e'), gid) == 403 &&
        gs["aaaaaaaaaaaaaaaa"].session == fresh, "used once: a second browser gets nothing, the first keeps its session");
  const std::string ck = "Cookie: ss_guest=" + fresh + "\r\n";
  CHECK(webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\nHost: pc:47281\r\n" + ck + "\r\n"), gs, 500, "", gid) == 0 && gid == "aaaaaaaaaaaaaaaa",
        "the cookie opens the guest's own API");
  CHECK(webui_guest_auth(req("GET /api/state HTTP/1.1\r\nHost: pc:47281\r\n" + ck + "\r\n"), gs, 500, "", gid) == 403, "but never the studio's state");
  CHECK(webui_guest_auth(req("POST /api/guest/action HTTP/1.1\r\nHost: pc:47281\r\n" + ck + "\r\n"), gs, 500, "", gid) == 403, "a POST without X-StudioSync: refused");
  CHECK(webui_guest_auth(req("GET /api/guest/live HTTP/1.1\r\nHost: 127.0.0.1:47281\r\nX-Forwarded-Host: pc.ts.net:8443\r\nOrigin: https://pc.ts.net:8443\r\n" + ck + "\r\n"),
                         gs, 500, "", gid) == 0, "through tailscale serve (https, its forwarded host): in");
  CHECK(webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\nHost: pc:47281\r\n" + ck + "\r\n"), gs, 1000, "", gid) == 403, "the session past its end: refused");
  CHECK(webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\nHost: pc:47281\r\nCookie: ss_guest=\r\n\r\n"), gs, 500, "", gid) == 403, "an empty cookie: refused");
  // public guests (rt-guestnet): their own port only, the code used on Join (POST), never on a GET
  CHECK(!webui_guest_path("POST", "/api/guest/redeem") && webui_guest_path("POST", "/api/guest/redeem", true) && !webui_guest_path("GET", "/api/guest/redeem", true) &&
        !webui_guest_path("GET", "/api/state", true) && !webui_guest_path("GET", "/index.html", true), "redeem: the public port's only, POST only; nothing of the studio's there either");
  WebGuest pg;
  pg.code = "fedcba9876543210fedcba98"; pg.code_until = 100; pg.until = 1000; pg.pub = true;
  gs["bbbbbbbbbbbbbbbb"] = pg;
  WebGuest tg;
  tg.code = "abababababababababababab"; tg.code_until = 100; tg.until = 1000;
  gs["cccccccccccccccc"] = tg;
  const std::string PH = "Host: pc.ts.net:10000\r\nX-Forwarded-Host: pc.ts.net:10000\r\nX-Forwarded-For: 203.0.113.9\r\n";
  CHECK(webui_guest_auth(req("GET /guest.html?g=fedcba9876543210fedcba98 HTTP/1.1\r\nHost: pc:47281\r\n\r\n"), gs, 10, fresh, gid) == 403 &&
        webui_guest_auth(req("GET /guest.html?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid) == 403 && !gs["bbbbbbbbbbbbbbbb"].code.empty(),
        "a public guest's code on the tailnet port: refused, and not used up");
  CHECK(webui_guest_auth(req("GET /guest.html?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 200 && gid == "bbbbbbbbbbbbbbbb" &&
        webui_guest_auth(req("GET /guest.html?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "\r\n"), gs, 11, fresh, gid, true) == 200 &&
        gs["bbbbbbbbbbbbbbbb"].code == "fedcba9876543210fedcba98" && gs["bbbbbbbbbbbbbbbb"].session.empty(), "public: GET shows the page, twice (a link preview), and uses nothing up");
  CHECK(webui_guest_auth(req("GET /guest.js HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 200 && gid.empty() &&
        webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 403 &&
        webui_guest_auth(req("GET /guest.html HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 403, "public: the script without a code; the page and the API not");
  CHECK(webui_guest_auth(req("GET /guest.html?g=abababababababababababab HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 403 &&
        webui_guest_auth(req("POST /api/guest/redeem?g=abababababababababababab HTTP/1.1\r\n" + PH + "X-StudioSync: 1\r\n\r\n"), gs, 10, fresh, gid, true) == 403 &&
        !gs["cccccccccccccccc"].code.empty(), "a tailnet guest's code on the public port: refused, not used up");
  CHECK(webui_guest_auth(req("POST /api/guest/redeem?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "\r\n"), gs, 10, fresh, gid, true) == 403 &&
        webui_guest_auth(req("POST /api/guest/redeem?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "X-StudioSync: 1\r\nOrigin: https://evil.example\r\n\r\n"), gs, 10, fresh, gid, true) == 403,
        "redeem without X-StudioSync, or from another site: refused");
  const std::string pfresh(32, 'd');
  CHECK(webui_guest_auth(req("POST /api/guest/redeem?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "X-StudioSync: 1\r\nOrigin: https://pc.ts.net:10000\r\n\r\n"), gs, 10, pfresh, gid, true) == 303 &&
        gid == "bbbbbbbbbbbbbbbb" && gs[gid].code.empty() && gs[gid].session == pfresh, "public: Join's POST redeems, once");
  CHECK(webui_guest_auth(req("POST /api/guest/redeem?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "X-StudioSync: 1\r\n\r\n"), gs, 11, std::string(32, 'e'), gid, true) == 403 &&
        webui_guest_auth(req("GET /guest.html?g=fedcba9876543210fedcba98 HTTP/1.1\r\n" + PH + "\r\n"), gs, 11, fresh, gid, true) == 403, "used: no second redeem, and its page isn't shown again");
  CHECK(webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\n" + PH + "Cookie: ss_pguest=" + pfresh + "\r\n\r\n"), gs, 500, "", gid, true) == 0 && gid == "bbbbbbbbbbbbbbbb" &&
        webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\n" + PH + "Cookie: ss_guest=" + pfresh + "\r\n\r\n"), gs, 500, "", gid, true) == 403,
        "public: its own cookie (ss_pguest) opens its API; by the tailnet's name, no");
  CHECK(webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\nHost: pc:47281\r\nCookie: ss_guest=" + pfresh + "; ss_pguest=" + pfresh + "\r\n\r\n"), gs, 500, "", gid) == 403 &&
        webui_guest_auth(req("GET /api/guest/events HTTP/1.1\r\n" + PH + "Cookie: ss_pguest=" + fresh + "; ss_guest=" + fresh + "\r\n\r\n"), gs, 500, "", gid, true) == 403,
        "a public guest's session on the tailnet, a tailnet guest's on the public port: refused");
  gs.erase("bbbbbbbbbbbbbbbb"); gs.erase("cccccccccccccccc");
  CHECK(webui_guest_set("aaaaaaaaaaaaaaaa", "0123456789abcdef01234567", 60, 600) == 1 && webui_guest_set("AAAAAAAAAAAAAAAA", "0123456789abcdef01234567", 60, 600) == 0 &&
        webui_guest_set("aaaaaaaaaaaaaaaa", "short", 60, 600) == 0 && webui_guest_set("aaaaaaaaaaaaaaaa", "0123456789abcdef01234567", 0, 600) == 0 &&
        webui_guest_set("aaaa", "0123456789abcdef01234567", 60, 600) == 0, "StudioSync_WebUIGuest: hex ids and codes, times given");
  webui_guest_set("aaaaaaaaaaaaaaaa", "", 0, 0);
}
// A browser guest's WebSocket: the handshake, then frames (masked, as a browser sends them).
static int ws_open(int port, const std::string &host, const std::string &cookie, std::string &resp)
{
  const int s = dial(port);
  if (s < 0) return -1;
  const std::string q = "GET /api/guest/live HTTP/1.1\r\nHost: " + host + "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\n"
                        "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n" + cookie + "\r\n";
  send(s, q.data(), (int)q.size(), 0);
  resp.clear();
  char c;
  while (resp.find("\r\n\r\n") == std::string::npos && recv(s, &c, 1, 0) == 1) resp += c;
  return s;
}
static void ws_put(int s, int op, const std::string &d, bool masked = true)
{
  std::string f(1, (char)(0x80 | op));
  const unsigned char m[4] = { 0x12, 0x34, 0x56, 0x78 };
  if (d.size() < 126) f += (char)((masked ? 0x80 : 0) | d.size());
  else { f += (char)((masked ? 0x80 : 0) | 126); f += (char)(d.size() >> 8); f += (char)(d.size() & 255); }
  if (masked) f.append((const char *)m, 4);
  for (size_t i = 0; i < d.size(); ++i) f += masked ? (char)(d[i] ^ m[i & 3]) : d[i];
  send(s, f.data(), (int)f.size(), 0);
}
// The next frame from the server: its opcode (-1 when the socket ended) and payload.
static int ws_get(int s, std::string &d)
{
  unsigned char h[2];
  auto all = [&](char *p, size_t n) { for (size_t at = 0; at < n;) { const int k = recv(s, p + at, (int)(n - at), 0); if (k <= 0) return false; at += (size_t)k; } return true; };
  if (!all((char *)h, 2)) return -1;
  unsigned long long n = h[1] & 127;
  if (n == 126) { unsigned char e[2]; if (!all((char *)e, 2)) return -1; n = (unsigned long long)e[0] << 8 | e[1]; }
  else if (n == 127) { unsigned char e[8]; if (!all((char *)e, 8)) return -1; n = 0; for (int i = 0; i < 8; ++i) n = n << 8 | e[i]; }
  d.assign((size_t)n, '\0');
  if (n && !all(&d[0], (size_t)n)) return -1;
  return h[0] & 15;
}
static void guest_live_tests(int link, const std::string &th, const std::string &ck_host)
{
  const std::string gid = "0123456789abcdef", gcode = "c0de0123456789abcdef0123";
  CHECK(webui_guest_set(gid.c_str(), gcode.c_str(), 60, 3600) == 1, "a guest link made");
  std::string r = get(link, "/guest.html?g=" + gcode, th);
  const size_t at = r.find("ss_guest=");
  const std::string session = at == std::string::npos ? "" : r.substr(at + 9, 32);
  CHECK(code(r) == 303 && r.find("Location: /guest.html\r\n") != std::string::npos && session.size() == 32 && r.find("HttpOnly") != std::string::npos &&
        r.find("SameSite=Lax") != std::string::npos, "the link on the studio's address: a session cookie, the address without the code");
  CHECK(code(get(link, "/guest.html?g=" + gcode, th)) == 403, "the same link again from another browser: refused (single use)");
  const std::string ck = "Cookie: ss_guest=" + session + "\r\n";
  CHECK(code(get(link, "/guest.html", th, ck)) == 200 && code(get(link, "/style.css", th, ck)) == 200, "the guest's page and its shared files");
  CHECK(code(get(link, "/", th, ck)) == 403 && code(get(link, "/api/state", th, ck)) == 403 && code(get(link, "/api/events", th, ck)) == 403 &&
        code(get(link, "/api/time", th, ck)) == 403 && code(get(link, "/app.js", th, ck)) == 403, "nothing of the studio's: its pages, state, every topic");
  CHECK(code(get(link, "/api/guest/events", th, ck_host)) == 403, "the studio's token doesn't open a guest's API");
  CHECK(std::string(webui_status()).find("\"" + gid + "\":{\"redeemed\":true,\"on\":true") != std::string::npos, "status: the guest redeemed");
  // their event stream: their topic only
  webui_publish(("guest-" + gid).c_str(), "{\"name\":\"Bo\"}");
  webui_publish("presence", "{\"secret\":\"band stuff\"}");
  webui_publish("guest-ffffffffffffffff", "{\"name\":\"someone else\"}");
  {
    const int s = dial(link);
    const std::string q = "GET /api/guest/events HTTP/1.1\r\nHost: " + th + "\r\n" + ck + "\r\n";
    send(s, q.data(), (int)q.size(), 0);
    std::string got;
    char b[4096];
    auto until = [&](const char *what) {
      for (int i = 0; i < 30 && got.find(what) == std::string::npos; ++i) { const int k = recv(s, b, sizeof b, 0); if (k <= 0) break; got.append(b, (size_t)k); }
      return got.find(what) != std::string::npos;
    };
    CHECK(until("\"name\":\"Bo\"") && got.find("band stuff") == std::string::npos && got.find("someone else") == std::string::npos, "the stream: their own topic, nothing else");
    webui_publish("chat", "{\"msgs\":[\"private\"]}");
    webui_publish(("guest-" + gid).c_str(), "{\"name\":\"Bo\",\"said\":\"next\"}");
    CHECK(until("\"said\":\"next\"") && got.find("private") == std::string::npos, "a change to theirs comes; another topic's never does");
    webui_guest_set(gid.c_str(), "", 0, 0);
    int k = 1;
    for (int i = 0; i < 30 && k > 0; ++i) k = recv(s, b, sizeof b, 0);
    CHECK(k <= 0, "ended (kicked): the stream closes");
    closesocket(s);
    CHECK(code(get(link, "/guest.html", th, ck)) == 403 && code(get(link, "/api/guest/events", th, ck)) == 403, "and the cookie opens nothing any more");
  }
  // again, for actions, uploads and live audio
  webui_guest_set(gid.c_str(), gcode.c_str(), 60, 3600);
  r = get(link, "/guest.html?g=" + gcode, th);
  const std::string s2 = r.find("ss_guest=") == std::string::npos ? "" : r.substr(r.find("ss_guest=") + 9, 32);
  const std::string ck2 = "Cookie: ss_guest=" + s2 + "\r\n";
  auto act = [&](const std::string &bd, const std::string &path) {
    return code(ask(link, "POST " + path + " HTTP/1.1\r\nHost: " + th + "\r\n" + ck2 + "X-StudioSync: 1\r\nContent-Length: " + std::to_string(bd.size()) + "\r\n\r\n" + bd));
  };
  const std::string ga = "/api/guest/action";
  while (*webui_poll()) {}
  CHECK(act("{\"topic\":\"chat\",\"text\":\"hi\"}", ga) == 202 &&
        std::string(webui_poll()) == "{\"topic\":\"guestweb\",\"gid\":\"" + gid + "\",\"a\":{\"topic\":\"chat\",\"text\":\"hi\"}}" && webui_poll_here() == 0,
        "a guest's action reaches Lua wrapped as theirs (any topic inside is only data)");
  CHECK(act("{\"x\":1},\"gid\":\"ffffffffffffffff\",\"y\":{\"z\":2}", ga) == 400 && act("{\"x\":\"}\"}", ga) == 202 && act("{\"x\":\"\\\"}\"}", ga) == 202 &&
        act("{\"x\":1} ", ga) == 400 && act("[1]", ga) == 400, "one object only: closing early to add a gid of its own is refused (strings and escapes understood)");
  while (*webui_poll()) {}
  CHECK(act("{\"topic\":\"chat\",\"text\":\"hi\"}", "/api/action") == 403, "the host's action path: refused for a guest");
  int ok = 0, busy = 0;
  for (int i = 0; i < 12; ++i) { const int c = act("{\"n\":" + std::to_string(i) + "}", ga); ok += c == 202; busy += c == 503; }
  CHECK(ok == 8 && busy == 4, "eight of a guest's actions wait at most (a flood can't fill the host's queue)");
  while (*webui_poll()) {}
  std::string take(5000, 'x');
  r = ask(link, "POST /api/guest/upload HTTP/1.1\r\nHost: " + th + "\r\n" + ck2 + "X-StudioSync: 1\r\nContent-Length: " + std::to_string(take.size()) + "\r\n\r\n" + take);
  const size_t ia = body(r).find("\"id\":\"");
  const std::string up = ia == std::string::npos ? "" : body(r).substr(ia + 6, 32);
  CHECK(code(r) == 200 && up.size() == 32 && up.compare(0, 16, gid) == 0, "a guest's upload: an id starting with their gid");
  r = ask(link, "POST /api/guest/upload HTTP/1.1\r\nHost: " + th + "\r\n" + ck2 + "X-StudioSync: 1\r\nContent-Length: 3\r\n\r\nabc");
  CHECK(code(r) == 200 && webui_save_upload(up.c_str(), "unused") == 0, "their next one lets their earlier one go");
  CHECK(code(ask(link, "POST /api/upload HTTP/1.1\r\nHost: " + th + "\r\n" + ck2 + "X-StudioSync: 1\r\nContent-Length: 3\r\n\r\nabc")) == 403, "the phones' upload path: refused for a guest");

  // live: the session mix down (stamped), the guest's sound up, into what this computer hears and sends, never back to them
  std::string resp;
  CHECK(webui_mix_wanted() == 0, "nobody live: the hook isn't wanted");
  int ws = ws_open(link, th, ck_host, resp);
  CHECK(code(resp) == 403, "the socket with the studio's token, not a guest's: refused");
  closesocket(ws);
  ws = ws_open(link, th, ck2, resp);
  CHECK(code(resp) == 101 && resp.find("Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=") != std::string::npos, "the guest's socket: 101, the right accept");
  for (int i = 0; i < 100 && webui_mix_wanted() == 0; ++i) sleep_ms(5);
  CHECK(webui_mix_wanted() == 1, "a guest live: the hook is wanted");
  std::string r2;
  const int ws2 = ws_open(link, th, ck2, r2);
  CHECK(code(r2) == 409, "a second window for the same guest: refused");
  closesocket(ws2);
  // the guest sends 300 ms of a 0.25 constant (16-bit), in 10 ms frames
  std::string up10(480 * 2, '\0');
  for (int i = 0; i < 480; ++i) { const short v = 8192; memcpy(&up10[(size_t)i * 2], &v, 2); }
  for (int i = 0; i < 30; ++i) ws_put(ws, 2, up10);
  sleep_ms(100);
  // the audio thread: 40 blocks of 240 frames of a -6 dB tone in REAPER's output
  std::vector<double> L(240), R(240);
  double heard = 0, talk_seen = 0;
  long long n = 0;
  const double t_before = direct_now();
  for (int b = 0; b < 40; ++b) {
    for (int k = 0; k < 240; ++k, ++n) { L[k] = 0.5 * sin(2 * 3.141592653589793 * 1000.0 * (double)n / 48000.0); R[k] = L[k]; }
    double *out[2] = { L.data(), R.data() };
    webui_guest_pre(12.5 + b * 0.005, true); // (the hook's pre call: this block's play position. rt-l7fix)
    webui_guest_audio(out, 2, 240, 48000.0);
    std::vector<float> t0(240, 0.f), t1(240, 0.f);
    float *talk[2] = { t0.data(), t1.data() };
    webui_guest_talk(talk, 2, 240);
    sleep_ms(5); // (as the audio thread: 240 frames every 5 ms, so the stamps are the real clock)
    for (int k = 0; k < 240; ++k) {
      const double base = 0.5 * sin(2 * 3.141592653589793 * 1000.0 * (double)(n - 240 + k) / 48000.0);
      heard = std::max(heard, fabs(L[k] - base));
      talk_seen = std::max(talk_seen, (double)t0[k]);
    }
  }
  CHECK(fabs(heard - 0.25) < 0.001, "the guest is heard here at their level (0.25 on top of REAPER's output)");
  CHECK(fabs(talk_seen - 0.25) < 0.001, "and goes on in the Talk sent to the bandmates");
  // the session mix the guest got: stamped frames of the tone, without themselves
  std::string d;
  bool tone = false, stamped = false;
  for (int i = 0; i < 40 && !tone; ++i) {
    const int op = ws_get(ws, d);
    if (op != 2 || d.size() < 16 + 4) continue;
    unsigned rate; double t;
    memcpy(&rate, &d[4], 4); memcpy(&t, &d[8], 8);
    stamped = d.compare(0, 4, std::string("SG1\0", 4)) == 0 && rate == 48000 && t >= t_before - 0.01 && t <= direct_now() + 0.01;
    short peak = 0;
    for (size_t k = 16; k + 4 <= d.size(); k += 4) { short l; memcpy(&l, &d[k], 2); peak = std::max(peak, l); }
    tone = peak > 16000 && peak < 16500; // (-6 dB: the tone alone, the guest's 0.25 not in it)
  }
  CHECK(stamped, "down: [SG1][rate 48000][the link clock of its first sample] then 16-bit stereo");
  CHECK(tone, "the session mix as it was before the guest went in (nobody hears themselves back)");
  CHECK(std::string(webui_status()).find("\"live\":true") != std::string::npos, "status: live, with their level");
  CHECK(std::string(webui_status()).find("\"gblock\":{\"t\":") != std::string::npos && std::string(webui_status()).find("\"pos\":12.695000,\"play\":true}") != std::string::npos,
        "status: the newest block's stamp and the play position its pre call read (rt-l7fix)");
  webui_guest_gain(gid.c_str(), 0.0);
  sleep_ms(150);
  for (int i = 0; i < 30; ++i) ws_put(ws, 2, up10);
  sleep_ms(100);
  heard = 0;
  for (int b = 0; b < 20; ++b) {
    std::fill(L.begin(), L.end(), 0.0); std::fill(R.begin(), R.end(), 0.0);
    double *out[2] = { L.data(), R.data() };
    webui_guest_audio(out, 2, 240, 48000.0);
    for (int k = 0; k < 240; ++k) heard = std::max(heard, fabs(L[k]));
  }
  CHECK(heard == 0, "the host's level for them at 0: silent here");
  ws_put(ws, 9, "hi");
  int op = 0;
  for (int i = 0; i < 400 && op != 10 && op >= 0; ++i) op = ws_get(ws, d);
  CHECK(op == 10 && d == "hi", "a ping gets its pong");
  ws_put(ws, 2, up10, false);
  for (int i = 0; i < 400 && op >= 0; ++i) op = ws_get(ws, d);
  CHECK(op < 0, "an unmasked frame (not a browser): the socket closes");
  closesocket(ws);
  for (int i = 0; i < 100 && webui_mix_wanted() != 0; ++i) sleep_ms(10);
  CHECK(webui_mix_wanted() == 0, "gone: the hook isn't wanted for them any more");
  ws = ws_open(link, th, ck2, resp);
  CHECK(code(resp) == 101, "back live");
  std::string big(60000, '\0');
  op = 0;
  for (int i = 0; i < 20; ++i) ws_put(ws, 2, big);
  for (int i = 0; i < 400 && op >= 0; ++i) op = ws_get(ws, d);
  CHECK(op < 0, "far more sound than real time (a flood): the socket closes");
  closesocket(ws);
  ws = ws_open(link, th, ck2, resp);
  webui_guest_set(gid.c_str(), "", 0, 0);
  op = 0;
  for (int i = 0; i < 400 && op >= 0 && op != 8; ++i) op = ws_get(ws, d);
  CHECK(op == 8 || op < 0, "kicked while live: the socket closes");
  closesocket(ws);
  CHECK(std::string(webui_status()).find(gid) == std::string::npos, "and the guest is gone from the status");
}

// rt-p11 (backlog 1.21, 1.22, 1.19): four guests live at once (it was two), each hearing the others but not itself, listeners hearing them,
// and a guest's ring read at a rate that follows its fill (the guest's sound card against REAPER's clock), not one sample per sample.
static double g_listen_dev = 0, g_listen_ref = 0; // (the listening tap's largest step above the tone's peak: rt-audience's feed, ahead of the guests before rt-p11)
static void listen_tap(const double *L, const double *, int len, double)
{
  for (int k = 0; k < len; ++k) g_listen_dev = std::max(g_listen_dev, L[k] - g_listen_ref);
}
static void guests_together_tests(int link, const std::string &th)
{
  const char *gids[4] = { "1111111111111111", "2222222222222222", "3333333333333333", "4444444444444444" };
  const char *codes[4] = { "c0de1111111111111111aaaa", "c0de2222222222222222aaaa", "c0de3333333333333333aaaa", "c0de4444444444444444aaaa" };
  int ws[4] = { -1, -1, -1, -1 }, live = 0;
  for (int i = 0; i < 4; ++i) {
    webui_guest_set(gids[i], codes[i], 60, 3600);
    const std::string r = get(link, std::string("/guest.html?g=") + codes[i], th);
    const size_t at = r.find("ss_guest=");
    const std::string ck = "Cookie: ss_guest=" + (at == std::string::npos ? std::string() : r.substr(at + 9, 32)) + "\r\n";
    std::string resp;
    ws[i] = ws_open(link, th, ck, resp);
    live += code(resp) == 101;
  }
  CHECK(live == 4, "four guests live at once (lib/guestweb.lua's four; it was two)");
  for (int i = 0; i < 100 && webui_mix_wanted() < 4; ++i) sleep_ms(5);
  // A sends a 0.25 constant, B 0.125 (300 ms each, 10 ms frames); C and D send nothing
  auto frame = [](short v) { std::string f(480 * 2, '\0'); for (int i = 0; i < 480; ++i) memcpy(&f[(size_t)i * 2], &v, 2); return f; };
  for (int i = 0; i < 30; ++i) { ws_put(ws[0], 2, frame(8192)); ws_put(ws[1], 2, frame(4096)); }
  sleep_ms(150);
  webui_listen_feed = listen_tap;
  std::vector<double> L(240), R(240);
  double heard = 0;
  long long n = 0;
  for (int b = 0; b < 40; ++b) {
    for (int k = 0; k < 240; ++k, ++n) { L[k] = 0.5 * sin(2 * 3.141592653589793 * 1000.0 * (double)n / 48000.0); R[k] = L[k]; }
    g_listen_ref = 0.5;
    double *out[2] = { L.data(), R.data() };
    webui_guest_audio(out, 2, 240, 48000.0);
    for (int k = 0; k < 240; ++k) heard = std::max(heard, L[k] - 0.5 * sin(2 * 3.141592653589793 * 1000.0 * (double)(n - 240 + k) / 48000.0));
    sleep_ms(5);
  }
  webui_listen_feed = nullptr;
  CHECK(fabs(heard - 0.375) < 0.002, "both guests heard here (0.25 + 0.125 on REAPER's output)");
  CHECK(g_listen_dev > 0.375 - 0.01, "and in what listeners hear (the tap was before the guests: it had the tone alone)");
  // each one's session mix: the tone, plus the others (16-bit peaks: the tone 16384, A 8192, B 4096), never themselves
  short peak[3] = { 0, 0, 0 };
  for (int g = 0; g < 3; ++g) {
    std::string d;
    for (int i = 0; i < 60; ++i) {
      if (ws_get(ws[g], d) != 2 || d.size() < 20) continue;
      for (size_t k = 16; k + 4 <= d.size(); k += 4) { short l; memcpy(&l, &d[k], 2); peak[g] = std::max(peak[g], l); }
    }
  }
  CHECK(abs(peak[0] - (16384 + 4096)) < 300, "A hears the session mix and B, not itself");
  CHECK(abs(peak[1] - (16384 + 8192)) < 300, "B hears the session mix and A, not itself");
  CHECK(abs(peak[2] - (16384 + 8192 + 4096)) < 300, "C (silent) hears both");
  // drift (rt-audio3; it was "read a little faster than real time", 0.5 %, until the pile was gone: at both ends of a guest's path that made
  // a guest 0.85 % sharp, rt-t1): 200 ms of A's sound waiting behind a pause (well over its 60 ms size), a ramp rising one 16-bit step a
  // sample. The ring starts at its size (the ramp's last 65 ms: what piled up is skipped in the silence) and plays at one sample a sample.
  for (int b = 0; b < 30; ++b) { std::fill(L.begin(), L.end(), 0.0); std::fill(R.begin(), R.end(), 0.0); double *out[2] = { L.data(), R.data() }; webui_guest_audio(out, 2, 240, 48000.0); }
  for (int i = 0; i < 20; ++i) {
    std::string f(480 * 2, '\0');
    for (int k = 0; k < 480; ++k) { const short v = (short)(i * 480 + k); memcpy(&f[(size_t)k * 2], &v, 2); }
    ws_put(ws[0], 2, f);
  }
  sleep_ms(500); // (all of it in the ring before the audio thread starts on it)
  double step = 0, first = -1;
  for (int b = 0; b < 12; ++b) {
    std::fill(L.begin(), L.end(), 0.0); std::fill(R.begin(), R.end(), 0.0);
    double *out[2] = { L.data(), R.data() };
    webui_guest_audio(out, 2, 240, 48000.0);
    if (first < 0 && L[120] != 0) first = L[120] * 32768 - 120; // (the ramp's value where its first block starts)
    if (b == 5) step = (L[239] - L[10]) / 229 * 32768; // (well inside what's played of the ramp)
  }
  printf("     guests: 200 ms of A's sound waiting: heard from the ramp's sample %.0f of 9600 on, at %.4f samples a sample\n", first, step);
  CHECK(first > 9600 - 0.075 * 48000 && first < 9600 - 0.055 * 48000, "a guest's ring starts at its size after a pause: what piled up behind it is skipped, not left as delay");
  CHECK(step > 0.9965 && step < 1.0035, "and it plays at one sample a sample, not sharp (it read the pile off at 0.5 %: a guest heard up to 0.85 % sharp)");
  // A guest whose link holds its sound (rt-audio3 round 2, from rt-r5: the guest pages on a laptop whose link pinged 84-748 ms; the host's
  // ring for each was a fixed 60 ms and ran dry at every hold, 437 times in 15 minutes). The ring now grows: when it has run dry it goes
  // to the hold that did it. A's ring runs dry, its link holds for 0.3 s and lets 0.3 s of sound go at once: the ring's size is then
  // that hold and more, and ten more 0.25 s bursts, each played out before the next comes, don't run it dry again.
  auto gnum = [&](const char *key) { // (A's number in the status: -1 when it isn't there)
    const std::string st = webui_status();
    const size_t at = st.find(std::string("\"") + gids[0] + "\":{"), k = at == std::string::npos ? at : st.find(std::string("\"") + key + "\":", at);
    return k == std::string::npos ? -1.0 : atof(st.c_str() + k + strlen(key) + 3);
  };
  auto drain = [&]() { // (the session mix each guest is sent, read and dropped: a guest that doesn't take it is let go once its socket is full)
    for (int g = 0; g < 4; ++g)
      for (;;) {
        fd_set rs; FD_ZERO(&rs); FD_SET(ws[g], &rs);
        timeval tv = { 0, 0 };
        char buf[16384];
        if (select(ws[g] + 1, &rs, nullptr, nullptr, &tv) <= 0 || recv(ws[g], buf, sizeof buf, 0) <= 0) break;
      }
  };
  auto blocks = [&](int nb) {
    for (int b = 0; b < nb; ++b) {
      std::fill(L.begin(), L.end(), 0.0); std::fill(R.begin(), R.end(), 0.0);
      double *out[2] = { L.data(), R.data() };
      webui_guest_audio(out, 2, 240, 48000.0);
      if (b % 10 == 9) drain();
    }
    drain();
  };
  blocks(40); // (what was left of the ramp, then dry)
  const double u0 = gnum("under"), s0 = gnum("size");
  for (int i = 0; i < 2; ++i) ws_put(ws[0], 2, frame(8192)); // (20 ms more, too little to start on: the hold is counted from here)
  sleep_ms(60);
  blocks(4);
  sleep_ms(300);
  for (int i = 0; i < 30; ++i) ws_put(ws[0], 2, frame(8192));
  sleep_ms(150);
  blocks(1);
  const double s1 = gnum("size");
  blocks(70); // (that burst, played out: dry again, once)
  const double u1 = gnum("under");
  for (int c = 0; c < 10; ++c) { // (in real time, as a link would: the socket takes sound no faster than three times that)
    for (int i = 0; i < 25; ++i) ws_put(ws[0], 2, frame(8192));
    sleep_ms(260);
    blocks(50);
  }
  const double u2 = gnum("under"), s2 = gnum("size");
  printf("     guests: A's ring ran dry (%.0f times so far, size %.2f s), then its link held 0.3 s: size %.2f s; ten 0.25 s bursts after: %.0f more times dry (size %.2f s)\n", u0, s0, s1, u2 - u1, s2);
  CHECK(u0 >= 1 && s1 >= 0.3 && s1 <= 0.8, "a guest's ring that ran dry goes to the hold that did it (it was a fixed 60 ms: dry at every hold, 437 times in 15 minutes)");
  CHECK(u2 - u1 <= 1 && s2 >= 0.25, "and bursts shorter than that don't run it dry again");
  for (int i = 0; i < 4; ++i) { webui_guest_set(gids[i], "", 0, 0); closesocket(ws[i]); }
  for (int i = 0; i < 100 && webui_mix_wanted() != 0; ++i) sleep_ms(10);
}

int main()
{
#ifdef _WIN32
  WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
  const char *tmp = getenv("TEMP");
#else
  const char *tmp = "/tmp";
#endif
  pure_tests();
  guest_pure_tests();

  const std::string dir = std::string(tmp ? tmp : ".") + "/ss_webui_test", pages = dir + "/pages", inbox = dir + "/inbox";
  mkdir_(dir.c_str()); mkdir_(pages.c_str()); mkdir_(inbox.c_str());
  spit(pages + "/index.html", "<!doctype html><title>t</title>");
  spit(pages + "/app.js", "console.log(1)");
  spit(pages + "/guest.html", "<!doctype html><title>guest</title>"); // (rt-browserjoin)
  spit(pages + "/style.css", "body{}");
  spit(dir + "/secret.txt", "not for the web");
  const char *studio = "studiosync-webtest", *secret = "web-test-secret-0123456789";
  const int link = 47391, web = 47392;
  const std::string tok = webui_token(secret), lh = "127.0.0.1:" + std::to_string(web), th = "pc.tail.ts.net:" + std::to_string(link);
  CHECK(direct_start(studio, secret, inbox.c_str(), link, "127.0.0.1") == 1, "the direct link listens (127.0.0.1, as its own test)");
  CHECK(webui_start(pages.c_str(), secret, web, "127.0.0.1") == 1, "the web UI listens on loopback");
  CHECK(webui_start(pages.c_str(), secret, web, "127.0.0.1") == 1, "starting again changes nothing");

  std::string r = get(web, "/", lh);
  CHECK(code(r) == 200 && body(r) == "<!doctype html><title>t</title>" && r.find("Content-Security-Policy") != std::string::npos &&
        r.find("Referrer-Policy: no-referrer") != std::string::npos, "this computer: the page, with the safety headers");
  CHECK(code(get(web, "/app.js", lh)) == 200, "and its script");
  CHECK(code(get(web, "/", "evil.example")) == 403, "another name for this computer: refused");
  r = get(web, "/../secret.txt", lh);
  CHECK(code(r) == 404 && r.find("not for the web") == std::string::npos, "nothing outside the pages' folder");
  CHECK(code(get(web, "/missing.html", lh)) == 404, "a page that isn't there: 404");
  CHECK(code(ask(web, "garbage\r\n\r\n")) == 400, "not HTTP: 400");

  // through the direct link's port, as a phone on Tailscale would come
  CHECK(code(get(link, "/", th)) == 403, "the link's port, no token: refused");
  r = get(link, "/?t=" + tok, th);
  CHECK(code(r) == 303 && r.find("Location: /\r\n") != std::string::npos && r.find("Set-Cookie: ss_webui=" + tok + ";") != std::string::npos &&
        r.find("HttpOnly") != std::string::npos && r.find("SameSite=Lax") != std::string::npos, "the token: a cookie, and the address without it");
  const std::string ck = "Cookie: ss_webui=" + tok + "\r\n";
  r = get(link, "/", th, ck);
  CHECK(code(r) == 200 && body(r).find("<title>t</title>") != std::string::npos, "the cookie: the page, on the link's port");
  const std::string act = "{\"topic\":\"chat\",\"text\":\"hi from the phone\"}";
  const std::string post = "POST /api/action HTTP/1.1\r\nHost: " + th + "\r\n" + ck + "Content-Type: application/json\r\nContent-Length: " +
                           std::to_string(act.size()) + "\r\n";
  CHECK(code(ask(link, post + "\r\n" + act)) == 403, "a POST without X-StudioSync: refused");
  CHECK(std::string(webui_poll()).empty(), "and nothing queued");
  CHECK(code(ask(link, post + "X-StudioSync: 1\r\n\r\n" + act)) == 202, "with it: accepted");
  CHECK(std::string(webui_poll()) == act && webui_poll_here() == 0, "the engine gets the action, marked not from this computer (lib/ai.lua)");
  CHECK(std::string(webui_poll()).empty() && webui_poll_here() == 0, "once");
  {
    const std::string lp = "POST /api/action HTTP/1.1\r\nHost: " + lh + "\r\nX-StudioSync: 1\r\nContent-Length: " + std::to_string(act.size()) + "\r\n";
    CHECK(code(ask(web, lp + "\r\n" + act)) == 202 && std::string(webui_poll()) == act && webui_poll_here() == 1, "this computer's own page: marked here");
    CHECK(code(ask(web, lp + "X-Forwarded-For: 100.64.0.9\r\n" + ck + "\r\n" + act)) == 202 && std::string(webui_poll()) == act && webui_poll_here() == 0,
          "through a proxy here (tailscale serve): not here");
  }
  CHECK(code(ask(web, "POST /api/action HTTP/1.1\r\nHost: " + lh + "\r\nX-StudioSync: 1\r\nContent-Length: 3\r\n\r\nabc")) == 400, "an action that isn't an object: 400");
  CHECK(code(ask(web, "POST /api/action HTTP/1.1\r\nHost: " + lh + "\r\nX-StudioSync: 1\r\nContent-Length: 99999\r\n\r\n{")) == 413, "too big: 413");
  // the link itself is unharmed: something that is neither HTTP nor a frame still gets the link's "not StudioSync's"
  {
    const int s = dial(link);
    send(s, "XXXXXXXXXXXXXXXX", 16, 0);
    char c = 9;
    const int k = recv(s, &c, 1, 0);
    closesocket(s);
    CHECK(k == 1 && c == 1, "the link's own refusal for anything else");
  }

  // state and the event stream
  webui_publish("presence", "{\"people\":[{\"user\":\"James\"}]}");
  webui_publish("Bad Topic", "{}");
  r = get(web, "/api/state", lh);
  CHECK(code(r) == 200 && body(r).find("\"presence\":{\"people\":[{\"user\":\"James\"}]}") != std::string::npos &&
        body(r).find("Bad Topic") == std::string::npos && body(r).find("\"engine\":true") != std::string::npos, "the state, by topic (a bad name ignored)");
  {
    const int s = dial(web);
    const std::string q = "GET /api/events HTTP/1.1\r\nHost: " + lh + "\r\n\r\n";
    send(s, q.data(), (int)q.size(), 0);
    std::string got;
    char b[4096];
    auto until = [&](const char *what) {
      for (int i = 0; i < 30 && got.find(what) == std::string::npos; ++i) { const int k = recv(s, b, sizeof b, 0); if (k <= 0) break; got.append(b, (size_t)k); }
      return got.find(what) != std::string::npos;
    };
    CHECK(until("\"user\":\"James\"") && got.find("text/event-stream") != std::string::npos, "the stream starts with everything");
    const auto t0 = std::chrono::steady_clock::now();
    webui_publish("chat", "{\"msgs\":[{\"text\":\"new\"}]}");
    CHECK(until("\"text\":\"new\""), "and sends a change as it's published");
    printf("     publish -> on the stream: %.2f ms\n", std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
    // after the first, only what changed: a big topic isn't sent again with every small one (James, rt)
    {
      const size_t at = got.rfind("\"text\":\"new\"");
      const size_t start = got.rfind("data: ", at), end = got.find("\n\n", at);
      const std::string ev = got.substr(start, end - start);
      CHECK(ev.find("\"delta\":true") != std::string::npos && ev.find("\"presence\"") == std::string::npos, "a change sends only its topic, marked delta");
    }
    webui_publish("presence", "{\"people\":[{\"user\":\"Chilio\"}]}");
    CHECK(until("Chilio"), "another topic's change comes too");
    {
      const size_t at = got.rfind("Chilio");
      const size_t start = got.rfind("data: ", at), end = got.find("\n\n", at);
      CHECK(got.substr(start, end - start).find("\"chat\"") == std::string::npos, "without the unchanged chat");
    }
    r = get(web, "/api/state", lh);
    CHECK(body(r).find("\"chat\"") != std::string::npos && body(r).find("Chilio") != std::string::npos && body(r).find("delta") == std::string::npos,
          "the state is still everything");
    closesocket(s);
  }
  r = get(link, "/api/status", th, ck);
  CHECK(code(r) == 404, "an unknown API path: 404");

  // a phone's take (lib/phonerec.lua): the link's clock, then the recording up and saved where Lua says
  r = get(link, "/api/time", th, ck);
  CHECK(code(r) == 200 && fabs(atof(body(r).c_str() + 7) - direct_now()) < 1.0, "/api/time: the link's clock");
  std::string take(300000, '\0');
  for (size_t i = 0; i < take.size(); ++i) take[i] = (char)(i * 7);
  const std::string up = "POST /api/upload HTTP/1.1\r\nHost: " + th + "\r\n" + ck + "X-StudioSync: 1\r\nContent-Length: ";
  CHECK(code(ask(link, up.substr(0, up.find("X-StudioSync")) + "Content-Length: 3\r\n\r\nabc")) == 403, "an upload without X-StudioSync: refused");
  CHECK(code(ask(link, up + "999999999\r\n\r\nx")) == 413, "an upload over the limit: 413");
  r = ask(link, up + std::to_string(take.size()) + "\r\n\r\n" + take);
  const size_t idat = body(r).find("\"id\":\"");
  const std::string id = idat == std::string::npos ? "" : body(r).substr(idat + 6, 16);
  CHECK(code(r) == 200 && id.size() == 16, "an upload: kept, with an id");
  const std::string saved = dir + "/take.wav";
  CHECK(webui_save_upload("nope", saved.c_str()) == 0, "an unknown id: nothing");
  CHECK(webui_save_upload(id.c_str(), (dir + "/no/such/folder/t.wav").c_str()) == -1, "a path that can't be written: -1");
  CHECK(webui_save_upload(id.c_str(), saved.c_str()) == (int)take.size(), "and kept for another try: saved");
  {
    FILE *f = fopen(saved.c_str(), "rb");
    std::string back;
    char b[65536];
    size_t k;
    while (f && (k = fread(b, 1, sizeof b, f)) > 0) back.append(b, k);
    if (f) fclose(f);
    CHECK(back == take, "byte for byte");
  }
  CHECK(webui_save_upload(id.c_str(), saved.c_str()) == 0, "and let go once saved");
  // rt-p5: past 4 MB an upload is written to a spool file as it arrives (not held in memory), and its SHA-256 is worked out by the thread that
  // received it, StudioSync_FileHash's way (a CR before an LF dropped, unless a NUL is in the bytes): Lua never reads the file whole
  {
    auto hexof = [](const std::string &m) { unsigned char h[32]; direct_sha256((const unsigned char *)m.data(), m.size(), h); char o[65]; for (int i = 0; i < 32; ++i) snprintf(o + i * 2, 3, "%02x", h[i]); return std::string(o); };
    auto signed_form = [](const std::string &m) { // sign.cpp as_signed
      if (memchr(m.data(), 0, m.size())) return m;
      std::string o;
      for (size_t i = 0; i < m.size(); ++i) if (!(m[i] == '\r' && i + 1 < m.size() && m[i + 1] == '\n')) o += m[i];
      return o;
    };
    auto read_back = [](const std::string &path) { std::string back; FILE *f = fopen(path.c_str(), "rb"); char b2[65536]; size_t k; while (f && (k = fread(b2, 1, sizeof b2, f)) > 0) back.append(b2, k); if (f) fclose(f); return back; };
    auto id_of = [](const std::string &resp) { const size_t at = resp.find("\"id\":\""); return at == std::string::npos ? std::string() : resp.substr(at + 6, 16); };
    std::string text; // 5 MB of lines, CR LF mostly, a lone CR here and there, one at the very end
    for (size_t i = 0; text.size() < 5u * 1024 * 1024; ++i) text += std::string(i % 97 == 0 ? "lone\rcr" : "a line of text") + (i % 7 == 0 ? "\r\n" : "\n");
    text += "\r";
    std::string big = take; // binary (the take above has NULs), 9 MB
    while (big.size() < 9u * 1024 * 1024) big += take;
    for (const std::string *m : { &text, &big }) {
      r = ask(link, up + std::to_string(m->size()) + "\r\n\r\n" + *m);
      const std::string bid = id_of(body(r));
      CHECK(code(r) == 200 && bid.size() == 16, m == &text ? "a big text upload: kept" : "a big binary upload: kept");
      CHECK(std::string(webui_upload_hash(bid.c_str())) == hexof(signed_form(*m)), m == &text ? "its SHA-256 as StudioSync_FileHash works it out (CR LF as LF), from the receiving thread" : "its SHA-256 over the raw bytes (a NUL is in them)");
      const std::string to = dir + (m == &text ? "/big.txt" : "/big.wav");
      CHECK(webui_save_upload(bid.c_str(), (dir + "/no/such/folder/t.wav").c_str()) == -1 && std::string(webui_upload_hash(bid.c_str())).size() == 64, "a path that can't be written: -1, and it's kept (spool file and hash)");
      CHECK(webui_save_upload(bid.c_str(), to.c_str()) == (int)m->size() && read_back(to) == *m, "saved: moved where Lua said, byte for byte");
      CHECK(webui_save_upload(bid.c_str(), to.c_str()) == 0 && std::string(webui_upload_hash(bid.c_str())).empty(), "and let go once saved");
    }
    CHECK(std::string(webui_upload_hash("nope")).empty() && std::string(webui_upload_hash(nullptr)).empty(), "no such upload: no hash");
    r = ask(link, up + "6\r\n\r\na\r\nb\rc"); // a small one is hashed the same way (held in memory)
    const std::string sid = id_of(body(r));
    CHECK(std::string(webui_upload_hash(sid.c_str())) == hexof("a\nb\rc"), "a small upload: the same rule");
    r = ask(link, up + std::to_string(big.size()) + "\r\n\r\n" + big); // the oldest let go (MAX_UPLOADS): a spooled one's file goes with it
    const std::string e1 = id_of(body(r));
    ask(link, up + "5\r\n\r\nhello");
    ask(link, up + "5\r\n\r\nhello");
    CHECK(std::string(webui_upload_hash(e1.c_str())).empty() && webui_save_upload(e1.c_str(), (dir + "/gone.wav").c_str()) == 0, "pushed out by newer ones: let go");
  }
  for (int i = 0; i < 3; ++i) ask(link, up + "5\r\n\r\nhello");
  CHECK(std::string(webui_status()).find("listening") != std::string::npos, "three more: the oldest let go, the server fine");
  // a file Lua offers (the phone app's mix to play along to): only by its id, streamed whole
  std::string mix(200000, '\0');
  for (size_t i = 0; i < mix.size(); ++i) mix[i] = (char)(i * 13);
  spit(dir + "/mix.wav", mix);
  CHECK(webui_offer("ab12", (dir + "/mix.wav").c_str()) == 1 && webui_offer("AB12", "x") == 0 && webui_offer("../x", "x") == 0 && webui_offer("", "x") == 0,
        "an offer: hex ids only");
  r = get(link, "/api/file?id=ab12", th, ck);
  CHECK(code(r) == 200 && body(r) == mix && r.find("Content-Length: 200000") != std::string::npos, "an offered file, byte for byte");
  CHECK(r.find("Accept-Ranges: bytes") != std::string::npos && r.find("Content-Type: application/octet-stream") != std::string::npos, "says it takes ranges; a WAV as bytes");
  // (rt-video2: the Project page's <video> asks for byte ranges as it seeks)
  r = get(link, "/api/file?id=ab12", th, ck + "Range: bytes=1000-1999\r\n");
  CHECK(code(r) == 206 && body(r) == mix.substr(1000, 1000) && r.find("Content-Range: bytes 1000-1999/200000") != std::string::npos &&
        r.find("Content-Length: 1000") != std::string::npos, "a range: 206, just those bytes");
  r = get(link, "/api/file?id=ab12", th, ck + "Range: bytes=199990-\r\n");
  CHECK(code(r) == 206 && body(r) == mix.substr(199990), "from a byte to the end");
  r = get(link, "/api/file?id=ab12", th, ck + "Range: bytes=-100\r\n");
  CHECK(code(r) == 206 && body(r) == mix.substr(199900), "the last bytes");
  r = get(link, "/api/file?id=ab12", th, ck + "Range: bytes=199000-500000\r\n");
  CHECK(code(r) == 206 && body(r) == mix.substr(199000) && r.find("Content-Range: bytes 199000-199999/200000") != std::string::npos, "past the end: cut to it");
  r = get(link, "/api/file?id=ab12", th, ck + "Range: bytes=200000-\r\n");
  CHECK(code(r) == 416 && r.find("Content-Range: bytes */200000") != std::string::npos && body(r).empty(), "starting past the end: 416");
  CHECK(code(get(link, "/api/file?id=ab12", th, ck + "Range: bytes=0-1,5-9\r\n")) == 200 && code(get(link, "/api/file?id=ab12", th, ck + "Range: items=1-2\r\n")) == 200 &&
        code(get(link, "/api/file?id=ab12", th, ck + "Range: bytes=x-\r\n")) == 200, "several ranges or a malformed one: the whole file");
  CHECK(code(get(link, "/api/file?id=ab12", th, "Range: bytes=0-9\r\n")) == 403, "a range still needs the token");
  spit(dir + "/clip.MP4", mix.substr(0, 5000));
  CHECK(webui_offer("cd56", (dir + "/clip.MP4").c_str()) == 1 && get(link, "/api/file?id=cd56", th, ck).find("Content-Type: video/mp4") != std::string::npos,
        "a video typed as one, so a <video> plays it");
  spit(dir + "/preview.opus", mix.substr(0, 3000));
  CHECK(webui_offer("cd56", (dir + "/preview.opus").c_str()) == 1 && get(link, "/api/file?id=cd56", th, ck).find("Content-Type: audio/ogg") != std::string::npos,
        "History's preview (Ogg Opus) typed as audio, so Safari plays it (rt-history2)");
  webui_offer("cd56", "");
  CHECK(code(get(link, "/api/file?id=ab12", th)) == 403, "and only with the studio's token");
  CHECK(code(get(link, "/api/file?id=cd34", th, ck)) == 404 && code(get(link, "/api/file?id=", th, ck)) == 404, "an id not offered: 404");
  CHECK(webui_offer("ab12", "") == 1 && code(get(link, "/api/file?id=ab12", th, ck)) == 404, "withdrawn: 404");
  // a screen share's sound (rt-share): REAPER's mix as raw 16-bit stereo, this computer's pages only
  CHECK(code(get(link, "/api/mix", th, ck)) == 403, "REAPER's mix: never on the link's port, token or not");
  CHECK(code(get(web, "/api/mix", lh, "X-Forwarded-For: 100.64.0.9\r\n" + ck)) == 403, "nor through a proxy here");
  CHECK(code(get(web, "/api/mix", lh)) == 503 && webui_mix_wanted() == 0, "no audio coming (REAPER's stopped): 503, and nobody streaming after");
  {
    std::atomic<bool> feeding{ true };
    std::thread feeder([&] { // (the audio hook's part: 10 ms blocks at 48 kHz, a 1 kHz tone at -6 dB, the right channel its negative)
      std::vector<double> L(480), R(480);
      long long n = 0;
      while (feeding) {
        for (int k = 0; k < 480; ++k, ++n) { L[k] = 0.5 * sin(2 * 3.141592653589793 * 1000.0 * (double)n / 48000.0); R[k] = -L[k]; }
        const double *out[2] = { L.data(), R.data() };
        webui_mix_feed(out, 2, 480, 48000.0);
        sleep_ms(10);
      }
    });
    const int s = dial(web);
    const std::string q = "GET /api/mix HTTP/1.1\r\nHost: " + lh + "\r\n\r\n";
    send(s, q.data(), (int)q.size(), 0);
    std::string got;
    char b[8192];
    for (int i = 0; i < 200 && (got.find("\r\n\r\n") == std::string::npos || got.size() - got.find("\r\n\r\n") < 4 + 48000 * 4 / 5); ++i) {
      const int k = recv(s, b, sizeof b, 0);
      if (k <= 0) break;
      got.append(b, (size_t)k);
    }
    const size_t he = got.find("\r\n\r\n");
    CHECK(code(got) == 200 && got.find("X-Rate: 48000\r\n") != std::string::npos && got.find("X-Channels: 2\r\n") != std::string::npos &&
          got.find("Content-Length") == std::string::npos, "this computer's page: a stream, its rate in X-Rate");
    CHECK(webui_mix_wanted() == 1, "the hook is wanted while it streams");
    const std::string pcm = he == std::string::npos ? "" : got.substr(he + 4);
    bool same = pcm.size() >= 48000 * 4 / 5;
    short peak = 0, l1 = 0, l2 = 0;
    const double c2 = 2 * cos(2 * 3.141592653589793 * 1000.0 / 48000.0);
    for (size_t i = 0; same && i + 4 <= pcm.size(); i += 4) {
      short l, r2;
      memcpy(&l, &pcm[i], 2); memcpy(&r2, &pcm[i + 2], 2);
      same = abs(l + r2) <= 1 && (i < 8 || fabs(l - (c2 * l1 - l2)) <= 3); // (left then right, the right the left's negative; each sample the tone's next)
      peak = std::max(peak, l);
      l2 = l1; l1 = l;
    }
    CHECK(same && peak > 16000 && peak < 16500, "200 ms of it: the tone at -6 dB, left then right, nothing lost or torn");
    closesocket(s);
    for (int i = 0; i < 200 && webui_mix_wanted() != 0; ++i) sleep_ms(10);
    CHECK(webui_mix_wanted() == 0, "the page gone: nobody streaming, the hook can come out");
    feeding = false;
    feeder.join();
  }
  guest_live_tests(link, th, ck); // (browser guests: rt-browserjoin)
  guests_together_tests(link, th); // (four live, hearing each other, heard by listeners, drift: rt-p11)
  const std::string st = webui_status();
  CHECK(st.find("\"listening\":true") != std::string::npos && st.find("\"token\":\"" + tok + "\"") != std::string::npos, "status says listening, with the token");

  webui_shutdown();
  direct_shutdown();
  sleep_ms(50);
  CHECK(get(web, "/", lh).empty(), "stopped: nothing listening");
  printf("%s (%d failed)\n", fails ? "FAILED" : "all ok", fails);
  return fails ? 1 : 0;
}

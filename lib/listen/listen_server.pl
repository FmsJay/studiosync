#!/usr/bin/perl
use strict; use warnings; use IO::Socket::INET; use IO::Select; use Cwd qw(realpath);
my ($root, $port, $beat, $prefix, $page) = @ARGV;
my $real_root = realpath($root) // $root;
my %types = (html => "text/html; charset=utf-8", wav => "audio/wav", flac => "audio/flac", mp3 => "audio/mpeg", ogg => "audio/ogg",
m4a => "audio/mp4", aif => "audio/aiff", aiff => "audio/aiff");
my $srv = IO::Socket::INET->new(LocalAddr => "127.0.0.1", LocalPort => $port, Listen => 8, ReuseAddr => 1) or die "listen: $!";
my $sel = IO::Select->new($srv);
$SIG{PIPE} = 'IGNORE';
$SIG{CHLD} = 'IGNORE';
sub alive { my @s = stat($beat); return @s && time - $s[9] < 120 }
while (alive()) {
next unless $sel->can_read(5);
my $c = $srv->accept or next;
my $pid = fork();
if (!defined $pid) { close $c; next }
if ($pid) { close $c; next }
close $srv;
$c->autoflush(1);
local $SIG{ALRM} = sub { exit 0 };
alarm 10;
my $req = <$c> // ""; my %h;
while (my $line = <$c>) { last if $line =~ /^\r?\n$/; $h{lc $1} = $2 if $line =~ /^([^:]+):\s*(.*?)\r?\n$/ }
alarm 0;
my ($method, $path) = $req =~ m{^(GET|HEAD) (\S+) HTTP} or do { print $c "HTTP/1.0 405 No\r\n\r\n"; close $c; exit 0 };
$path =~ s/\?.*$//; $path =~ s/%([0-9A-Fa-f]{2})/chr(hex($1))/ge;
$path = substr($path, length $prefix) if $prefix && index($path, $prefix) == 0;
$path =~ s{^/+}{};
my $ok = $path !~ /\.\./ && ($path eq "_band/listen.html" || $path =~ m{^[^/]+/(mixes|practice)/[^/]+\.(wav|flac|mp3|ogg|m4a|aif|aiff)$}i);
my $is_page = $path eq "_band/listen.html";
my $file = $is_page ? ($page // "") : "$root/$path";
my $real = $ok && !$is_page ? (realpath($file) // "") : "";
$ok = $ok && $file ne "" && ($is_page || (!-l $file && index($real, "$real_root/") == 0));
unless ($ok && -f $file) { print $c "HTTP/1.0 404 Not here\r\nContent-Length: 0\r\n\r\n"; close $c; exit 0 }
my $len = -s $file; my ($from, $to, $status) = (0, $len - 1, "200 OK"); my $extra = "";
if (($h{range} // "") =~ /^bytes=(\d*)-(\d*)$/) {
if ($1 ne "") { $from = $1; $to = $2 < $len ? $2 : $len - 1 if $2 ne "" } elsif ($2 ne "") { $from = $len - $2; $from = 0 if $from < 0 }
if ($from > $to) { print $c "HTTP/1.0 416 Range\r\nContent-Range: bytes */$len\r\n\r\n"; close $c; exit 0 }
$status = "206 Partial Content"; $extra = "Content-Range: bytes $from-$to/$len\r\n";
}
alarm 600;
my ($ext) = $file =~ /\.(\w+)$/;
print $c "HTTP/1.0 $status\r\nContent-Type: " . ($types{lc $ext} // "application/octet-stream") . "\r\nContent-Length: " . ($to - $from + 1) .
"\r\nAccept-Ranges: bytes\r\n$extra\r\n";
if ($method eq "GET" && open(my $fh, "<:raw", $file)) {
seek($fh, $from, 0); my $left = $to - $from + 1;
while ($left > 0) { my $n = read($fh, my $buf, $left < 65536 ? $left : 65536) or last; last unless print $c $buf; $left -= $n }
close $fh;
}
close $c;
exit 0;
}

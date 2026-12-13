#!/usr/bin/perl
# Keizaal Online's Discord Rich Presence, from the Mac side: its in-game plugin (Data/Platform/Plugins/skymp5-activity.js)
# dials Discord's Windows pipe, which Wine keeps to itself. Same app id, texts and player count; runs until killed
# (scripts/discord-presence.sh stops it with the game), Discord then drops the presence with the closed socket.
#   discord-presence.pl <server-ip>
use strict; use warnings; use JSON::PP; use HTTP::Tiny; use IO::Socket::UNIX; use IO::Select;
$SIG{PIPE} = 'IGNORE'; $| = 1;
my ($ip) = @ARGV; my $json = JSON::PP->new->utf8; my $start = time * 1000;
my $dir = ($ENV{TMPDIR} // '/tmp') =~ s{/$}{}r;

sub frame { my ($s, $op, $d) = @_; my $b = $json->encode($d); print {$s} pack('VV', $op, length $b) . $b }
sub reply {   # one frame's JSON, or undef on timeout/EOF
  my ($s, $wait) = @_; IO::Select->new($s)->can_read($wait) or return;
  sysread($s, my $h, 8) == 8 or return; my ($op, $n) = unpack 'VV', $h; my $b = '';
  while (length $b < $n) { sysread($s, $b, $n - length $b, length $b) or return }
  eval { $json->decode($b) } // {};
}
sub activity {
  my $i = shift;
  { cmd => 'SET_ACTIVITY', nonce => "" . rand, args => { pid => $$, activity => {
    details => 'Roleplaying on Keizaal Online', state => defined $i->{online} ? "Playing: $i->{online}/$i->{maxPlayers}" : 'Roleplaying',
    timestamps => { start => $start },
    assets => { large_image => 'keizaal_online', large_text => 'Keizaal Online - Skyrim Roleplaying in MP' },
    buttons => [{ label => 'Download', url => 'https://keizaal.com' }, { label => 'Discord', url => 'https://discord.gg/ETkhf9cSam' }] } } };
}

my ($s, $last, $next);
while (1) {
  unless ($s) {   # Discord not open (yet), or it quit: try again
    ($s) = grep defined, map { IO::Socket::UNIX->new(Peer => "$dir/discord-ipc-$_") } 0 .. 9;
    $s or do { sleep 15; next };
    frame($s, 0, { v => 1, client_id => '1351639307839864893' });
    my $r = reply($s, 10);
    unless ($r && ($r->{evt} // '') eq 'READY') { warn "discord presence: no READY from Discord\n"; undef $s; sleep 15; next }
    print "discord presence: connected\n"; ($last, $next) = ('', 0);
  }
  if (time >= $next) {
    $next = time + 60;
    my $r = HTTP::Tiny->new(timeout => 5)->get("http://$ip:3002/api/server-info");
    my $a = activity($r->{success} && eval { $json->decode($r->{content}) } || {});
    my $key = $a->{args}{activity}{state};
    if ($key ne $last) { frame($s, 1, $a) or do { undef $s; next }; $last = $key }
  }
  next unless IO::Select->new($s)->can_read(5);
  my $r = reply($s, 0) or do { print "discord presence: Discord closed the connection\n"; undef $s; next };
  warn "discord presence: $r->{data}{message}\n" if ($r->{evt} // '') eq 'ERROR';
}

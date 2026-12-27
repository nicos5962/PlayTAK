package Plugins::PlayTAK::Formats::TAK;

# Tag reader for TAK files.
# - Tags: the APEv2 tag at the end of the file, read here (Audio::Scan does not know TAK), else the tags
#   ffprobe finds (ID3), then the core APE mapping (TRACK -> TRACKNUM, ALBUM ARTIST -> ALBUMARTIST, ...).
# - Audio properties: ffprobe; the length is exact (samples / sample rate).
# No findFrameBoundaries: cue sheet tracks are cut by time when ffmpeg decodes (custom-convert.conf).

use strict;
use warnings;
use base qw(Slim::Formats);

use JSON::XS qw(decode_json);

use Slim::Formats::APE;
use Slim::Utils::Log;
use Slim::Utils::Misc;
use Slim::Utils::Unicode;

my $log = logger('plugin.playtak');

use constant HAS_HEADER => 0x80000000;

sub getTag {
    my ($class, $file) = @_;
    return {} unless $file;

    my $probe  = _probe($file) or return;
    my $stream = ($probe->{streams} || [])->[0] || {};
    my $rate   = $stream->{sample_rate} || 0;
    my $secs   = $rate && $stream->{duration_ts} ? $stream->{duration_ts} / $rate
               : ($stream->{duration} || ($probe->{format} || {})->{duration} || 0);

    unless ($rate && $secs) {
        $log->warn("no audio properties found for $file");
        return;
    }

    my $tags = _readApeTags($file);

    # no APEv2 tag (e.g. ID3): the tags ffprobe found
    unless (%$tags) {
        my $found = ($probe->{format} || {})->{tags} || {};
        $tags->{ uc $_ } = $found->{$_} for grep { length($found->{$_} // '') } keys %$found;
        $tags->{'ALBUM ARTIST'} //= delete $tags->{ALBUM_ARTIST} if exists $tags->{ALBUM_ARTIST};
    }

    my $size = -s $file;
    $tags->{SIZE}         = $size;
    $tags->{OFFSET}       = 0;
    $tags->{SECS}         = $secs + 0;
    $tags->{RATE}         = $rate + 0;
    $tags->{CHANNELS}     = $stream->{channels} + 0 if $stream->{channels};
    $tags->{SAMPLESIZE}   = ($stream->{bits_per_raw_sample} || 16) + 0;
    $tags->{BITRATE}      = int($size * 8 / $secs);
    $tags->{LOSSLESS}     = 1;
    $tags->{CONTENT_TYPE} = 'tak';

    # "1/14" and "1/2": keep the number, the total goes to its own field
    if (defined $tags->{TRACK} && !ref $tags->{TRACK} && $tags->{TRACK} =~ m{^\s*(\d+)\s*/\s*(\d+)}) {
        $tags->{TRACK} = $1;
        $tags->{TRACKTOTAL} //= $2;
    }
    if (defined $tags->{DISC} && !ref $tags->{DISC} && $tags->{DISC} =~ m{^\s*(\d+)\s*/\s*(\d+)}) {
        $tags->{DISCNUMBER} //= $1;
        $tags->{DISCC}      //= $2;
        delete $tags->{DISC};
    }

    Slim::Formats::APE->doTagMapping($tags);

    return $tags;
}

sub getCoverArt {
    my ($class, $file) = @_;
    return unless $file;

    local $ENV{AUDIO_SCAN_NO_ARTWORK} = 0;
    return _readApeTags($file)->{'COVER ART (FRONT)'};
}

# {UPPER CASE KEY => value}; a multi-valued text item (values separated by NUL) is an array.
# Binary items: only the front cover is kept (its data, without the file name before it).
sub _readApeTags {
    my ($file) = @_;
    my %tags;

    open my $fh, '<:raw', $file or do {
        $log->warn("could not open $file: $!");
        return \%tags;
    };

    my $size = -s $fh;
    my $footer;

    # the footer is the last 32 bytes, or comes before an ID3v1 tag
    for my $end ($size, $size - 128) {
        next if $end < 32;
        seek $fh, $end - 32, 0;
        read $fh, my $buf, 32;
        if (substr($buf, 0, 8) eq 'APETAGEX') {
            $footer = [$end, $buf];
            last;
        }
    }

    unless ($footer) {
        close $fh;
        return \%tags;
    }

    my ($end, $buf) = @$footer;
    my ($version, $length, $count) = unpack('V V V', substr($buf, 8, 12));

    if ($length < 32 || $length > $end) {
        $log->warn("bad APEv2 footer in $file");
        close $fh;
        return \%tags;
    }

    seek $fh, $end - $length, 0;
    read $fh, my $data, $length - 32;
    close $fh;

    my $at = 0;
    for (1 .. $count) {
        last if $at + 8 > length $data;
        my ($n, $flags) = unpack('V V', substr($data, $at, 8));
        my $zero = index($data, "\0", $at + 8);
        last if $zero < 0;

        my $key   = uc substr($data, $at + 8, $zero - $at - 8);
        my $value = substr($data, $zero + 1, $n);
        $at = $zero + 1 + $n;

        if (($flags >> 1 & 3) == 1) {    # binary
            next unless $key eq 'COVER ART (FRONT)';
            $value =~ s/^[^\0]*\0//;
            $tags{$key} = $ENV{AUDIO_SCAN_NO_ARTWORK} ? length $value : $value;
            next;
        }

        my @values = grep { length } map { Slim::Utils::Unicode::utf8decode($_) } split /\0/, $value;
        next unless @values;
        $tags{$key} = @values > 1 ? \@values : $values[0];
    }

    return \%tags;
}

sub _probe {
    my ($file) = @_;

    my $ffprobe = Slim::Utils::Misc::findbin('ffprobe') || 'ffprobe';
    my @cmd = ($ffprobe, qw(-v quiet -print_format json -show_format -show_streams -select_streams a:0), $file);
    unshift @cmd, '/usr/bin/timeout', '30' if -x '/usr/bin/timeout';

    open my $ph, '-|', @cmd or do {
        $log->warn("could not run ffprobe for $file: $!");
        return;
    };
    my $json = do { local $/; <$ph> };
    close $ph;

    my $probe = eval { decode_json($json // '') };
    $log->warn("no ffprobe result for $file") unless $probe;
    return $probe;
}

1;

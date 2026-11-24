use strict;
use warnings;

my $xmlfile = '1784747577-wdOhOgtBrD@260721.ACA.xml';

if ($xmlfile =~ /\@(\d{6})/) {
    print "basename = [$1]\n";
} else {
    print "basename FAILED\n";
}

if ($xmlfile =~ /\.AC([A-Z])/i) {
    print "session = [", uc($1), "]\n";
} else {
    print "session FAILED\n";
}
sub dump_chars {
    my ($s) = @_;
    my @chars = split //, $s;
    foreach my $c (@chars) {
        printf "CHAR [%s] HEX [%02X]\n", $c, ord($c);
    }
}
sub dump_bytes {
    my ($s) = @_;
    my @bytes = unpack("C*", $s);
    for my $i (0 .. $#bytes) {
        printf "%3d: HEX [%02X]\n", $i, $bytes[$i];
    }
}

my $XML='1784747577-wdOhOgtBrD@260721.ACA.xml';
print "XML file $XML\n\n";
dump_bytes($xmlfile);


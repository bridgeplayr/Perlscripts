#!/usr/bin/perl -w
#
use JSON::PP qw(decode_json) ;

my @jsonf = glob "1*.json" ;
foreach my $json (@jsonf) {
	open (JSON, $json) or die "\"$json\": $!\n\n";
	my $biggulp = <JSON> ;
	$biggulp =~ s/null/""/g ; # decode_json has a problem with "null" arguments
	my $hashref = decode_json($biggulp) ;

	my %json   = %{$hashref} ; # top level hash
	next if not exists $json{'event'} ; # corrupt json file?
	my %event  = %{$json{'event'}};
	my %pairs  = %{$json{'pairs'}};
	my %boards = %{$json{'boards'}};
	print "no results in $json\n" if not exists $boards{$bdnum}{'results'};
}

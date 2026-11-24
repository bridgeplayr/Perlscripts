#!/usr/bin/perl -w
#
# Open the JSON files in \users\rick\documents\bridgedb\*.json and get the fields 
# required to build an eventDB consisting of 4 tables:
# Events, Players, HandsDDS, Results.  
# The JSON files include 3 top level hashes: event, 
# players, & boards (hands). Unused top level hashes: 'creator', 'version'
#
# If starting from scratch, include the header line as the first line of
# the table - this identifies all of the fields in the table.  For later
# incremental additions to the existing table, you don't need to add the
# header.

use JSON::PP qw(decode_json) ;

my $home  =
"G:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\regression\\";

chdir $home or die "Can't cd to $home: $!\n";

open (LOG, ">G:\\Documents\\bridge\\BridgeDB\\Perlscripts\\sorttry.txt")
				or die "sorttry.txt: $!\n";

#foreach my $clubres ('results','Corvallis_results','Albany_results','NewDeal_results') {
foreach my $clubres ('Corvallis_results','Albany_results') {
	foreach my $year (2020..2021) {
		#next if $year < 2018 and $clubres =~ /_results/;
		#next if $year > 2017 and $clubres eq 'results';
		foreach my $mo (1..12) {

		# next unless ($clubres eq 'results' and $year == 2015 and $mo ==3); # limit the sample for debug

			my $month = sprintf "%02u", $mo;
			my $path = $home . $clubres . "\\" . "$year"."\\"."$month";
		
			print LOG "globbing $path\\\*.json\n";

			my @files = glob ("$path\\*.json") ;
			push @jsonf,@files;

		}
	}
}

# print join ("\n",sort @jsonf), "\n";

foreach my $jf (sort byGameId @jsonf) {
	# foreach my $jf (@jsonf) {
		# print "Handling file: $jf\n";
		print "JSON file: $jf\n";
}	

sub byGameId {
  # probably very costly in cpu effort

	my ($cluba, $clubb, $GameIda, $GameIdb);
	$_ = $a ;
	($cluba, $GameIda ) =
	/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	$_ = $b ;
	($clubb, $GameIdb ) =
	/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;

	$GameIda cmp $GameIdb
						||
	$cluba cmp $clubb 
};

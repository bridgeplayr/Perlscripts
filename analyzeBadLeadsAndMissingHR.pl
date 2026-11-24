#!/usr/bin/perl -w

use strict;
use File::Basename; # parsing filename & dirname from a full path filespec
use Getopt::Std;

my $debug = 0;
my $overwrite = 0;

getopts("od"); # get 'overwrite' and 'debug' boolean flags
our ($opt_d, $opt_o);

if ( $opt_d ) {
 	$debug = 1 ; print "debug is true\n" ;
 }
if ( $opt_o ) {
 	$overwrite = 1 ; print "overwrite is true\n" if $debug ;
}

# create the log from this grep cmd from a cygwin window
#  for f in $(ls *results/2*/*/*.{htm,HTM} | grep -v iPhone) ; do echo $f; grep -c "No hand" $f ; grep -c -P '"badlead"' $f; grep -c " vs " $f ; done >RegressionBadleadCountPerCent_Corrected.txt
#
# which produces output like this:
# results/2010/12/101206AA.HTM
# 0   -> count of the string "No hand record"
# 0   -> count of the string "badlead"
# 338 -> count of the string " vs " which is the number of results
# 
my $inputfromgrep = $ARGV[0] if defined $ARGV[0] ;

	open (BLLOG, $inputfromgrep) or die "unable to open $inputfromgrep: $!\n";
	my $txtfile = "actions.txt";
	open (TXT, ">$txtfile") or die "unable to open output file $txtfile: $! \n";

	my (%game_info, $gameId, $path) ;
	while (my $line = <BLLOG>) {
		chomp $line;
		if ($line =~ m/iPhone/i) { #skip next 3 lines of iPhone data
			my $foo = <BLLOG>;
			$foo = <BLLOG>;
			$foo = <BLLOG>;
			next;
		}
		next if $line =~ m/ls/; # carelessness

		if ( $line =~ m/results/ ) {
			($path, $gameId) = $line =~ /(.*\/)(\S+)\.htm$/i ;
			# print "$path $gameId \n";
			$game_info{$gameId}{'path'} = $path ;
			$game_info{$gameId}{'htmfile'} = $line ;
			my $missingcount = <BLLOG>;
			chomp $missingcount ;
			$game_info{$gameId}{'MissingHR'} = $missingcount ;
			my $badleadcount = <BLLOG>;
			chomp $badleadcount;
			$game_info{$gameId}{'Badleads'} = $badleadcount ;
			my $nresults = <BLLOG>;
			chomp $nresults;
			$game_info{$gameId}{'nresults'} = $nresults  ;
		}
	}

	foreach my $game (sort keys %game_info) {
		if ($game_info{$game}{'MissingHR'}) {
			print "find a HR for $game_info{$game}{'htmfile'}\n";
		} elsif ($game_info{$game}{'nresults'} > 0) {
			my $percent = sprintf "%3.0f", 100 * $game_info{$game}{'Badleads'} / $game_info{$game}{'nresults'} ;
			if ( $percent > 40 ) {
				my $gamesession = substr($game,0,7);
				my $winpath = $game_info{$game}{'path'} ;
				$winpath =~ s/\//\/\//g ;
				print "searching for $winpath$gamesession\*\.bri\n";
				my @possibleHR = glob ("..//$winpath$gamesession*.{pbn,bri}") ;
				print "game $game has $percent% bad leads. Check for rotated hands in ",
					join " ",@possibleHR,"\n";
				print TXT "viewbri.pl -d -f ", join " ",@possibleHR,"\n";
			}
		}
	}


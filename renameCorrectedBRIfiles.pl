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

	open (BRI, "<brifiles.txt") or die "unable to open brifiles.txt: $!\n";
	my $outfile = "renameBRI.bat";
	open (OUT, ">$outfile") or die "unable to open output file $outfile: $! \n";

	my ($line1, $line2, $prefix1, $prefix2);
	while (my $line1 = <BRI>) {
		chomp $line1;
		$prefix1 = $line1 =~ /(.*)\.bri/i ;
		if ($line1 =~ /_corrected/ and $line1 =~ /$prefix2/ ) { # rename prev line if not also 'corrected'
			if ($line2 =~ /_corrected/) { # oops - 2 consec lines w/ 'corrected' - next
			} else {
				print OUT "mv $line2 $line2\.not \n"; #then rename the previous file
			}
			next;
		}
		$line2 = <BRI> ;
		chomp $line2;
		$prefix2 = $line2 =~ /(.*)\.bri/i ;

		if ($line2 =~/$prefix1/i and $line2 =~ /corrected/) {
				print OUT "mv $line1 $line1\.not \n"; #then rename the previous file
		}
	}

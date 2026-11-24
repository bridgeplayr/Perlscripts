#!/usr/bin/perl -w

# $mpnumbnamepts.csv = $ARGV[0];
#
# script changes the letter of a player number to its numeric value, then
# outputs the line to STDOUT
#
# use it lak dis: mpletter2number.pl mpnumsandnames.csv>mpnumsandnames2.csv

die <<"MSG2" unless scalar @ARGV > 0;

$0 is expecting a mpplayer file which may contain player numbers with a
letter as the first "number".  This script converts that letter to its
corresponding number I=>0, J=>1 etc

MSG2

			open (MPF, "$ARGV[0]") or die "$ARGV[0]: $!\n";
			while (<MPF>) {
				chomp;
				$line = $_ ;
				if ( m/^\D/ ) { # if first char is non-numeric,
					$num = chr(ord(substr($line,0,1))-25) ;
					$line =~ s/^\D/$num/;
				}
				print "$line\n";
			}
			close (MPF) or die "$ARGV[0]: $!\n";


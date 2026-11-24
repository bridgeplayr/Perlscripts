#!/usr/bin/perl -w

# copy text from a PDF HR file and paste the text into a word doc.
# Hands with 1 or more void will have <16 lines.  Query user for which hand 
# has a void and in what suit.
#
use strict;
use File::Basename; # parsing filename & dirname from a full path filespec
use Getopt::Std;

#my $debug = 0;
#my $overwrite = 0;

#getopts("od"); # get 'overwrite' and 'debug' boolean flags
#our ($opt_d, $opt_o);

#if ( $opt_d ) {
#$debug = 1 ; print "debug is true\n" ;
#}
#if ( $opt_o ) {
#$overwrite = 1 ; print "overwrite is true\n" if $debug ;
#}
my $pdf = $ARGV[0];
open (PDF, "<$pdf") or die "unable to open $pdf: $!\n";
my $outfile = $pdf . '.pbn';
open (OUT, ">$outfile") or die "unable to open output file $outfile: $! \n";

my $nlines=0; my $bdnum = 1; my (@chars, $ans, @bd, @handlines, $foo);


while (my $line = <PDF>) {
	chomp $line;
	# $line =~ s/10/T/g ; # replace '10' with 'T' do this manually so bd 10
	# doesn't become bd T

	if ($line =~ /^\?/) { # skip next 18 lines 
		#print "ignoring $line from bd $bdnum and next 17 lines\n";
		$foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>; 
		$foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>; 
		$foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>; 
		$foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>; $foo=<PDF>;
		if ($nlines < 16 ) {
			my $nvoids = 16-$nlines ;
			ASK:
			for my $void (1..$nvoids) {
				warn  "$nvoids void(s) detected in board $bdnum.\n";
		  	warn  "Enter hand with void (NESW) and void suit (SHDC).\n" ;
				chomp ($ans = <STDIN>);
				$ans =~ s/\s*//g ; #strip whitespace
      	@chars = split //, $ans;
				if ($chars[0] !~ /[NESW]/i or $chars[1] !~ /[SHDC]/i ) {
					redo ASK;
				}
				print uc $chars[0]," hand is void in ", uc $chars[1]," in board $bdnum.\n";
				#      11       N             S        = KT62
				$bd[$bdnum]{uc $chars[0]}{uc $chars[1]} = "";
			}
		}
		$bdnum++;	
		$nlines=0;
	} elsif ( $line =~ /Avg HCP/ or $line =~ /Eve|Aft|Mor/i or $line =~ /RECAP/
									or $line =~ /Dlr/) {
			# stray text 
		next ;
	} else	{ # line is none of the above cases, so must be a string of card(s)
		$nlines++;
		# $line =~ s/10/T/; # 10 is represented as a T
		$line =~ s/\s*//; # remove any space place-holders
		push @handlines, $line;
		# print "keeping line $nlines: $line for board $bdnum\n";
	}
}

# walk thru the array of handlines and fill in hands, testing for existence of a 
# void as you go
#
my @hand=qw(N N N N W W W W E E E E S S S S); # 4 seats
my @suit=qw(S H D C S H D C S H D C S H D C); # 4 suits/seat
my $ix=0; # line counter 0-15

$bdnum=1; # start over
foreach my $ln (@handlines) {
	if (defined $bd[$bdnum]{$hand[$ix]}{$suit[$ix]} 
				and $bd[$bdnum]{$hand[$ix]}{$suit[$ix]} eq "") { # this is a void line
 		# print "bd $bdnum $hand[$ix] hand is void in $suit[$ix]\n";
		$ix++ ; 
		if ($ix == 16) {# then the last void was clubs in south hand(=15th line)
			$bdnum++;
			$ix =0; 
	  	$bd[$bdnum]{$hand[$ix]}{$suit[$ix]} = $ln; # put into first line of next bd
		} else {
	  	$bd[$bdnum]{$hand[$ix]}{$suit[$ix]} = $ln; # put into next line
			$ix++ ; 
		}
	} else { # this is not a void line
	  $bd[$bdnum]{$hand[$ix]}{$suit[$ix]} = $ln; # put into line
		$ix++;
	}
	if ($ix == 16) {
		print "\nBoard ",$bdnum,"\n";
		for my $i (0..3) {
			print "\t$bd[$bdnum]{$hand[$i]}{$suit[$i]}\n";
		}
		for my $i (4..7) {
			print "$bd[$bdnum]{$hand[$i]}{$suit[$i]}\t\t$bd[$bdnum]{$hand[$i+4]}{$suit[$i+4]}\n"
		}
		for my $i (12..15) {
			print "\t$bd[$bdnum]{$hand[$i]}{$suit[$i]}\n";
		}
		$ix = 0;
		$bdnum++;
	}
}
$bdnum--;

my $dlr ;
my $vul ;
print OUT "% Created from a PDF very cleverly by Rick Garvin\n";
foreach my $bd (1..$bdnum) {
	($dlr, $vul) = dealerVul($bd);
	print OUT "[Board \"$bd\"]\n";
	print OUT "[Dealer \"$dlr\"]\n";
	print OUT "[Vulnerable \"$vul\"]\n";
	my $Whand = $bd[$bd]{'W'}{'S'}.'.'.$bd[$bd]{'W'}{'H'}.'.'.$bd[$bd]{'W'}{'D'}.'.'.$bd[$bd]{'W'}{'C'};
	my $Nhand = $bd[$bd]{'N'}{'S'}.'.'.$bd[$bd]{'N'}{'H'}.'.'.$bd[$bd]{'N'}{'D'}.'.'.$bd[$bd]{'N'}{'C'};
	my $Ehand = $bd[$bd]{'E'}{'S'}.'.'.$bd[$bd]{'E'}{'H'}.'.'.$bd[$bd]{'E'}{'D'}.'.'.$bd[$bd]{'E'}{'C'};
	my $Shand = $bd[$bd]{'S'}{'S'}.'.'.$bd[$bd]{'S'}{'H'}.'.'.$bd[$bd]{'S'}{'D'}.'.'.$bd[$bd]{'S'}{'C'};
	print OUT "[Deal \"W:$Whand $Nhand $Ehand $Shand\"]\n\n";
}

sub dealerVul {
  # Returns dealer and vulnerability for given board number.
  my ($hnum) = @_;
  # Order beginning at board 1, 17, 33, etc
  my @dealer_order = ('N', 'E', 'S', 'W');
  # Vulnerability order and where the order starts on boards 1, 5, 9, 13.
  my @vul_order = ('None', 'NS', 'EW', 'Both');

  $hnum--;
  $hnum %= 16;
  my $d4 = $hnum % 4;
  my $v4 = (($hnum / 4) + $d4) % 4;

  return ($dealer_order[$d4], $vul_order[$v4]);
}


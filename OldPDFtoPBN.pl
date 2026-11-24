#!/usr/bin/perl -w

# copy text from a PDF HR file and paste the text into a word doc.
# Hands with 1 or more void will have <16 lines.  Manually edit a void and
# replace with '-'
#
# e.g.
# Par (added as trigger that next line has board #, except when it has a sacrifice contract)
# 1 Dlr: N Vul: None 
# 10      [Spades in N hand - this is what we want]
# KJT932  [Hearts in N hand ...
# then W, then E, then S
#    ...
# ? other detritus
# 6     								[HCP]
# 0 23
# 11
# EW 2?; N 3?; EW 1N; 
# S 2?; EW 1?; EW 1?;   [makeabel contracts]
# Par +100: EW 3?×-1
#
#    next hand
# 2 E Dlr: Vul: N-S 
# ...
#

use strict;
use File::Basename; # parsing filename & dirname from a full path filespec
use Getopt::Std;

my $pdf = $ARGV[0];
open (PDF, "<$pdf") or die "unable to open $pdf: $!\n";
my $outfile = $pdf . '.pbn';
open (OUT, ">$outfile") or die "unable to open output file $outfile: $! \n";

my $bdnum = 1; my @bd;

while (my $line = <PDF>) {
	chomp $line;
	if ($line =~ /Dlr/ ) {# line has bdnum 
			($bdnum) = $line =~ /^(\d+)/ ;
			print "reading bd $bdnum\n";
			next;
	}
	next if ($line =~/^$/ or $line =~ /Deals/ or $line =~ /Vul/);
	$line =~ s/10/T/g ; # replace '10' with 'T', but not board 10

	# if ($line !~ /^$/) { # one suit from one hand; next 15 lines contain cards for other seats: NWES
		($bd[$bdnum]{'N'}{'S'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'H'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'D'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'C'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		print "\tN: $bd[$bdnum]{'N'}{'S'}.$bd[$bdnum]{'N'}{'H'}.$bd[$bdnum]{'N'}{'D'}.$bd[$bdnum]{'N'}{'C'}\n";
		($bd[$bdnum]{'W'}{'S'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'H'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'D'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'C'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'S'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'H'} ) = $line =~ /^(.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'D'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'C'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		print "W: $bd[$bdnum]{'W'}{'S'}.$bd[$bdnum]{'W'}{'H'}.$bd[$bdnum]{'W'}{'D'}.$bd[$bdnum]{'W'}{'C'}\t";
		print "\tE: $bd[$bdnum]{'E'}{'S'}.$bd[$bdnum]{'E'}{'H'}.$bd[$bdnum]{'E'}{'D'}.$bd[$bdnum]{'E'}{'C'}\n";
		($bd[$bdnum]{'S'}{'S'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'H'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'D'} ) = $line =~ /^(.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'C'} ) = $line =~ /^(.*)$/; 
		print "\tS: $bd[$bdnum]{'S'}{'S'}.$bd[$bdnum]{'S'}{'H'}.$bd[$bdnum]{'S'}{'D'}.$bd[$bdnum]{'S'}{'C'}\n";
	# }
}

# the hands are placed in the PDF file in order N,W,E,S, but PBN expects hands
# in order W,N,E,S.  sheesh.  Just to be sure, put 'W:' before first hand.

my $dlr ;
my $vul ;
print OUT "% Created from a PDF very cleverly by Rick Garvin\n";
foreach my $bd (1..$bdnum) {
#foreach my $bd (19..$bdnum) {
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


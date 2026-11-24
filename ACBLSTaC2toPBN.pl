#!/usr/bin/perl -w

# copy text from a PDF HR file and paste the text into a word doc.
# Hands with 1 or more void will have <16 lines.  Query user for which hand 
# has a void and in what suit.
#
# Another strain of ACBL STaC HR as of Aug 2014 from Bridge Composer
# much easier to read - all data is linear, no text boxes or mixed lines
# e.g.
# Par (added as trigger that next line has board #, except when it has a sacrifice contract)
# 1
# N Deals
# None Vul ? 1052
# ? 102                 [cards! this is what we want]
#    ...
# ? 10
# 6     								[HCP]
# 0 23
# 11
# EW 2?; N 3?; EW 1N; 
# S 2?; EW 1?; EW 1?;   [makeable contracts]
# Par +100: EW 3?×-1
# 2
# E Deals
# N-S Vul
# ...
#
# Voids again are difficult - when pasting from the PDF they display as a non-printing character
# which vim doesn't detect very well.  Match fails to find it.  Edit the source and delete it; then,
# the match /\? (.*)/ will capture a null.  Perfect.  Just what you want.

use strict;
use File::Basename; # parsing filename & dirname from a full path filespec
use Getopt::Std;

my $pdf = $ARGV[0];
open (PDF, "<$pdf") or die "unable to open $pdf: $!\n";
my $outfile = $pdf . '.pbn';
open (OUT, ">$outfile") or die "unable to open output file $outfile: $! \n";

my $nlines=0; my $bdnum = 1; my (@chars, $ans, @bd, @handlines, $foo);

while (my $line = <PDF>) {
	chomp $line;
	if (eof PDF) {$bdnum--}; # to keep bdnum from advancing beyond the last bd
	$line =~ s/10/T/g ; # replace '10' with 'T' NO-do this manually
	$line =~ s/—//g ; # replace null with ''
	$line =~ s/^.* Vul\s+//; # sometimes '? '+cards follows 'Vul', so strip it out.  Grrr.

	next if $line =~ /^[NSEW]+/ or $line =~ /^\d+/ or $line =~ /Par/;
	next if $line =~ /Set/ or $line =~ /Printed/ or $line =~ /,/; # as in 'August 19, 2014'
	#if ($line =~ /Par/ ) {# next line has bdnum except when it has another par contract 
					              # so test for NS and EW
		#next if eof PDF; # so you can exit at eof
		#$line = <PDF>; 
		#if ($line =~ /(\d+)/ ) {
			# $bdnum = $1 ;
			# print "reading bd $bdnum\n";
			#} else {
			#next;
			#}
		#}
	# next if ($line =~ /Deals/) ;
	# Nope ... or ($line =~ /Vul/);

	if ($line =~ /^\?/) { # one suit from one hand; next 15 lines contain cards for other seats: NWES
		($bd[$bdnum]{'N'}{'S'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'H'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'D'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'N'}{'C'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		print "reading bd $bdnum\n";
		print "\tN: $bd[$bdnum]{'N'}{'S'}.$bd[$bdnum]{'N'}{'H'}.$bd[$bdnum]{'N'}{'D'}.$bd[$bdnum]{'N'}{'C'}\n";
		($bd[$bdnum]{'W'}{'S'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'H'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'D'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'W'}{'C'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'S'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'H'} ) = $line =~ /^\? (.*)$/; 
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'D'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'E'}{'C'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		print "W: $bd[$bdnum]{'W'}{'S'}.$bd[$bdnum]{'W'}{'H'}.$bd[$bdnum]{'W'}{'D'}.$bd[$bdnum]{'W'}{'C'}\t";
		print "\tE: $bd[$bdnum]{'E'}{'S'}.$bd[$bdnum]{'E'}{'H'}.$bd[$bdnum]{'E'}{'D'}.$bd[$bdnum]{'E'}{'C'}\n";
		($bd[$bdnum]{'S'}{'S'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'H'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'D'} ) = $line =~ /^\? (.*)$/;
		$line = <PDF>; $line =~ s/10/T/g ; 
		($bd[$bdnum]{'S'}{'C'} ) = $line =~ /^\? (.*)$/; 
		print "\tS: $bd[$bdnum]{'S'}{'S'}.$bd[$bdnum]{'S'}{'H'}.$bd[$bdnum]{'S'}{'D'}.$bd[$bdnum]{'S'}{'C'}\n";
		$bdnum++ unless eof PDF;
	}
}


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


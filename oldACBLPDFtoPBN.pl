#!/usr/bin/perl -w

# copy text from a STaC PDF HR file viewer then paste the text into a word doc.
# These hands are easier to parse since a void is indicated by white space 
# following the suit indicator (S J9 S S 8532 S Q852) The second hand has no 
# spades.  Yay.
#
# ACBL STaC pdf files cut and paste differently from other PDF files which put 
# each hand into a sort of HTML table structure.  ACBL presents the hands as a 
# long line of text - sometimes containing one suit, sometimes two lines are
# jumbled together - S+H or H+D but never D+C:
# 	first two hands of May 8, 2013 Wed morning Western Conf STaC
# 	S K6 S 6											 North spades, Bd 1 & 2
# 	H D A942 KQ109 H D A10987 753  W/E H+D together "
#		C 952 C A985									 South clubs      "
#											or
#		S A874 S 984
#		H QJ103 H K4
#		D J63 D K862
#		C Q8 C J1076
#	Sometimes a board number is sprinkled in, but fairly easy to detect, or simply
#	edit them out.  While you're manually editing, sub T for '10'.
#		H D AQ74 KJ1095 3<- H D J7654 A432 4<- H D 8 1085 5<- H D Q9864 7 6<-
#
# earlier version of ACBL stac game PDF 110823:
# Dlr N S 9865 Dlr E S 65 << "Dlr" always designates North cards (usually just Sp but sometimes S+H)
#
# Vl None H D C 3 982 AJ875 1 <- bd# Vl N-S H D C AKQ7532 92 87 2 <- bd#
#
# S H AJ2 8542 S H K73 J97 S H J74 J6 S H K982 984  << "S" w/o 'Dlr' means W&E hands
#
# D C QJ4 1093 D C 653 KQ62 D C Q75 AQ532 D C J103 J96
#
# S Q104 S AQ103   << second "S" w/o 'Dlr' means S hand 
#
# H D AKQ106 AK107 H D 10 AK864
#
# C 4 C K104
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

# Each 'section' of the file contains either 2 or 4 hands.  

# Each 2-hand section has 7 lines: bds 1 & 2 and 19 & 20
# Line 1: 'Dlr X' S xxxx 'Dlr X' S xxx [norths' spades]
# Line 2: 'Vl None/Both/N-S/E-W' 'H D C' xx xx xx bd# 'H D C' xx xx xx bd# [2 norths' H&D&C]
# Line 3: 'S H' xx xx 'S H' xx xx 'S H' xx xx 'S H' xx xx [2 W & Es' spades & hearts]
# Line 4: 'D C' xx xx 'D C' xx xx 'D C' xx xx 'D C' xx xx [2 W & Es' diamonds & clubs]
# Line 5: 'S' xx 'S' xx [2 souths' spades]
# Line 6: 'H D' xx xx 'H D' xx xx [2 souths' hearts & diamonds]
# Line 7: 'C' xx 'C' xx [2 souths' clubs]

# Each 4-hand section has 11 lines:
# The 4-hand sections contain bds 3-6, 7-10, 11-14, 15-18, etc.
# Line 1: 'Dlr X' S xxxx 'Dlr X' S xxx 'Dlr X' S xxxx 'Dlr X' S xxx [4 norths' spades]
# Line 2: 'Vl None/Both/N-S/E-W' 'H D' xx xx bd# 'Vl ..' 'H D' xx xx bd# ... [4 norths' H&D]
# Line 3: 'C' xx 'C' xx 'C' xx 'C' xx [4 norths' clubs]
# Line 4: 'S' xx 'S' xx 'S' xx 'S' xx 'S' xx 'S' xx 'S' xx 'S' xx [4 W & Es' spades]
# Line 5: 'H' xx 'H' xx 'H' xx 'H' xx 'H' xx 'H' xx 'H' xx 'H' xx [4 W & Es' hearts]
# Line 6: 'D' xx 'D' xx 'D' xx 'D' xx 'D' xx 'D' xx 'D' xx 'D' xx [4 W & Es' diamonds]
# Line 7: 'C' xx 'C' xx 'C' xx 'C' xx 'C' xx 'C' xx 'C' xx 'C' xx [4 W & Es' clubs]
# Line 8: 'S' xx 'S' xx 'S' xx 'S' xx [4 souths' spades]
# Line 9: 'H' xx 'H' xx 'H' xx 'H' xx [4 souths' hearts]
# Line 10: 'D' xx 'D' xx 'D' xx 'D' xx [4 souths' diamonds]
# Line 11: 'C' xx 'C' xx 'C' xx 'C' xx [4 souths' clubs]

# A section's first line always begins with 'Dlr X' with the spades for the 2 or 4 north
# hands.  The second line always begins with 'Vl None/Both/N-S/E-W' + H/D/C if it is
# a 2-bd section, or 'Vl ... + H/D' if it is a 4-bd section, again
# for the north hands.  For a 2-bd section, the third line begins with 'S H', and is the  
# W & E hands' spades and hearts, followed by a line with 'D C' containing W & E
# hands' diamonds and clubs.  
# S (if 2nd line was H/D/C).  If the third line begins with C, it is the north hands' 
# clubs.  If the third line begins with S, it is the West+East hands' spades.  If the 
# 

###################################################################################
# 
# After all that work, you must still manually add a space for a void.  Crap.
#
#
###################################################################################

my $pdff = $ARGV[0];
open (PDF, "<$pdff") or die "unable to open $pdff: $!\n";
my $pbnfile = $pdff . '.pbn';
open (PBN, ">$pbnfile") or die "unable to open output file $pbnfile: $! \n";

my $nlines=0; 
my $bdnum = 1; 
my @bds;
my @bd;
my @seat=qw(N WE S ); # 4 seats
my $nhands = 0 ;
my $currentseat ;
my (@HDCbd,@HDbd,@SH,@DC,@HD,@S,@H,@D,@C);
my $suit;
my @bdnums;
my $nbunches;

while (my $line = <PDF>) {
	chomp $line;

	# skip DD lines
	if ($line =~ /^NS/ or $line =~ /^EW/) {
		next;
	}

	if ($line =~ /Dlr \w /) { # Dlr contain two or four north hands' spades
		$nbunches = $line =~ s/Dlr \w //g; # remove 'Dlr X '; leaves "S xx" "S xx" ["S xx" "S xx"]
  	@S = $line =~ /S (\w*)/g; # Spades in 2 or 4 north hands
		$nhands = scalar( @S); # 2 or 4
		# print "found $nhands spade hands: ",join ',',@S,"\n";
		next;
	}
	if ($line =~ /Vl/) { # Vl lines contain bdnums for 2 or 4 hands as well as H+D+C or just H+D
		$line =~ s/Vl [NoneSE\-WBoth]+ //g; # remove all Vul designation
		# print "Vl line after subst $line\n";
		if ($line =~ /^H D C /) { # must match H D C first
			@HDCbd = $line =~ /H D C (\w*) (\w*) (\w*)\s+(\d+)/g ; # H+D+C for 2 north hands
			@H      = ( $HDCbd[0], $HDCbd[4] ); # list of 2 norths' hearts
			@D      = ( $HDCbd[1], $HDCbd[5] ); # list of 2 norths' diamonds
			@C      = ( $HDCbd[2], $HDCbd[6] ); # list of 2 norths' clubs
			@bdnums = ( $HDCbd[3], $HDCbd[7] ); # list of 2 board nums
			# print "2-section north's clubs line=$line clubs:",join ',',@C,"\n";
			# print "HDCbd found: ", join ',',@HDCbd, "\n";
		} elsif ($line =~ /H D / ) { # must match H D second
			@HDbd 	= $line =~ /H D (\w*) (\w*)\s+(\d+)/g ; # H+D for 4 north hands
			# print "4-section north's H/D+bd line=$line H/D+bd:",join ',',@HDbd,"\n";
			# print "HDbd found: ", join ',',@HDbd, "\n";
			$line = <PDF>; # get next line - clubs for 4 north hands
			chomp $line;
			@C    	= $line =~ /C (\w*)/g;
			# print "4-section north's clubs line=$line clubs:",join ',',@C,"\n";
			@H      = ( $HDbd[0], $HDbd[3], $HDbd[6], $HDbd[9] );  # list of 4 norths' hearts
			@D      = ( $HDbd[1], $HDbd[4], $HDbd[7], $HDbd[10] ); # list of 4 norths' diamonds
			@bdnums = ( $HDbd[2], $HDbd[5], $HDbd[8], $HDbd[11] ); # list of 4 board nums
		}
		# print "boards found: ", join ',',@bdnums, "\n";
		# Now that we know which hands we have start putting the suits into the 2
		# or 4 north hands
		foreach my $indx (0 .. $nhands-1) { # 2 or 4
			$bdnum = $bdnums[$indx];
			$bd[$bdnum]{'N'}{'S'} = $S[$indx];
			$bd[$bdnum]{'N'}{'H'} = $H[$indx];
			$bd[$bdnum]{'N'}{'D'} = $D[$indx];
			$bd[$bdnum]{'N'}{'C'} = $C[$indx];
		}
		next;
	}
	# if we didn't match 'Dlr' or 'Vl', then we have reached either W&E's suits,
	# or south's suits.  
	#
	# If this is a 2-hand section, W&E's spades & hearts are combined in one
	# line: 'S H' and there are 4 'bunches' of S+H.  Their diamonds and clubs
	# are also combined in one line; 4 bunches of 'D C'.  South's spades are
	# contained in 1 line with 2 bunches.  South's hearts and diamonds are
	# combined on 1 lines 'H D' with 4 bunches.  South's clubs are in 2 bunches
	# on the last line.
	#
	# If this is a 4-hand section, each line has only 1 suit, so it's easy to
	# distinguish W&E suits from south's: W&E have 8 suit bunches while south
	# has 4 suit bunches.

	if ($line =~ /^S H /) { # 2-hand section: W&E's spades and hearts
  	@SH = $line =~ /S H (\w*) (\w*)/g; # Spades & hearts for W&E
		# rely on $bdnums to still be valid!
		$bd[$bdnums[0]]{'W'}{'S'} = $SH[0];
		$bd[$bdnums[0]]{'W'}{'H'} = $SH[1];
		$bd[$bdnums[0]]{'E'}{'S'} = $SH[2];
		$bd[$bdnums[0]]{'E'}{'H'} = $SH[3];
		$bd[$bdnums[1]]{'W'}{'S'} = $SH[4];
		$bd[$bdnums[1]]{'W'}{'H'} = $SH[5];
		$bd[$bdnums[1]]{'E'}{'S'} = $SH[6];
		$bd[$bdnums[1]]{'E'}{'H'} = $SH[7];
		next;
	}
	if ($line =~ /^D C /) { # 2-hand section: W&E's diamonds and clubs
  	@DC = $line =~ /D C (\w*) (\w*)/g; # diamonds & clubs for W&E
		# rely on $bdnums to still be valid!
		$bd[$bdnums[0]]{'W'}{'D'} = $DC[0];
		$bd[$bdnums[0]]{'W'}{'C'} = $DC[1];
		$bd[$bdnums[0]]{'E'}{'D'} = $DC[2];
		$bd[$bdnums[0]]{'E'}{'C'} = $DC[3];
		$bd[$bdnums[1]]{'W'}{'D'} = $DC[4];
		$bd[$bdnums[1]]{'W'}{'C'} = $DC[5];
		$bd[$bdnums[1]]{'E'}{'D'} = $DC[6];
		$bd[$bdnums[1]]{'E'}{'C'} = $DC[7];
		next;
	}
	if ($line =~ /^H D /) { # 2-hand section: south's hearts and diamonds
  	@HD = $line =~ /H D (\w*) (\w*)/g; # hearts & diamonds for south
		# print "2-section south's H/D line=$line H/D:",join ',',@HD,"\n";
		# rely on $bdnums to still be valid!
		$bd[$bdnums[0]]{'S'}{'H'} = $HD[0];
		$bd[$bdnums[0]]{'S'}{'D'} = $HD[1];
		$bd[$bdnums[1]]{'S'}{'H'} = $HD[2];
		$bd[$bdnums[1]]{'S'}{'D'} = $HD[3];
		next;
	}
	# all the rest are single suit lines - can only be W&E or south
	if ($line =~ /^S /) { # someone's spades - how many bunches?
		@S    = $line =~ /S (\w*)/g;
		$nbunches = 0+@S; 
		# if this is a 2-hand section, these are the 2 bunches of south's spades
		# if this is a 4-hand section, these could be the 8 bunches of W&E or 
		# the 4 bunches of south's spades
		if ($nbunches == 2 ) { # must be 2 souths' spades
			$bd[$bdnums[0]]{'S'}{'S'} = $S[0];
			$bd[$bdnums[1]]{'S'}{'S'} = $S[1];
		} elsif ($nbunches == 4 and $nhands == 4) { # must be 4 south's spades
			$bd[$bdnums[0]]{'S'}{'S'} = $S[0];
			$bd[$bdnums[1]]{'S'}{'S'} = $S[1];
			$bd[$bdnums[2]]{'S'}{'S'} = $S[2];
			$bd[$bdnums[3]]{'S'}{'S'} = $S[3];
		} elsif ($nhands ==4) { # must be 4 W&E's spades
			$bd[$bdnums[0]]{'W'}{'S'} = $S[0];
			$bd[$bdnums[0]]{'E'}{'S'} = $S[1];
			$bd[$bdnums[1]]{'W'}{'S'} = $S[2];
			$bd[$bdnums[1]]{'E'}{'S'} = $S[3];
			$bd[$bdnums[2]]{'W'}{'S'} = $S[4];
			$bd[$bdnums[2]]{'E'}{'S'} = $S[5];
			$bd[$bdnums[3]]{'W'}{'S'} = $S[6];
			$bd[$bdnums[3]]{'E'}{'S'} = $S[7];
		} else {
			print "nhands wasn't 2 or 4 when reading a 'S' line!\n";
		}
		next;
	}
	if ($line =~ /H /) { # someone's hearts - how many bunches?
		@H    = $line =~ /H (\w*)/g;
		$nbunches = 0+@H; 
		# if this is a 2-hand section, these are the 2 bunches of south's hearts
		# if this is a 4-hand section, these could be the 8 bunches of W&E or 
		# the 4 bunches of south's hearts
		if ($nbunches == 2 ) { # must be 2 souths' hearts
			$bd[$bdnums[0]]{'S'}{'H'} = $H[0];
			$bd[$bdnums[1]]{'S'}{'H'} = $H[1];
		} elsif ($nbunches == 4 and $nhands == 4) { # must be 4 south's hearts
			$bd[$bdnums[0]]{'S'}{'H'} = $H[0];
			$bd[$bdnums[1]]{'S'}{'H'} = $H[1];
			$bd[$bdnums[2]]{'S'}{'H'} = $H[2];
			$bd[$bdnums[3]]{'S'}{'H'} = $H[3];
		} elsif ($nhands ==4) { # must be 4 W&E's hearts
			$bd[$bdnums[0]]{'W'}{'H'} = $H[0];
			$bd[$bdnums[0]]{'E'}{'H'} = $H[1];
			$bd[$bdnums[1]]{'W'}{'H'} = $H[2];
			$bd[$bdnums[1]]{'E'}{'H'} = $H[3];
			$bd[$bdnums[2]]{'W'}{'H'} = $H[4];
			$bd[$bdnums[2]]{'E'}{'H'} = $H[5];
			$bd[$bdnums[3]]{'W'}{'H'} = $H[6];
			$bd[$bdnums[3]]{'E'}{'H'} = $H[7];
		} else {
			print "nhands wasn't 2 or 4 when reading a 'H' line!\n";
		}
		next;
	}
	if ($line =~ /^D /) { # someone's diamonds - how many bunches?
		@D    = $line =~ /D (\w*)/g;
		$nbunches = 0+@D; 
		# if this is a 2-hand section, these are the 2 bunches of south's diamonds
		# if this is a 4-hand section, these could be the 8 bunches of W&E or 
		# the 4 bunches of south's diamonds
		if ($nbunches == 2 ) { # must be 2 souths' diamonds
			$bd[$bdnums[0]]{'S'}{'D'} = $D[0];
			$bd[$bdnums[1]]{'S'}{'D'} = $D[1];
		} elsif ($nbunches == 4 and $nhands == 4) { # must be 4 south's diamonds
			$bd[$bdnums[0]]{'S'}{'D'} = $D[0];
			$bd[$bdnums[1]]{'S'}{'D'} = $D[1];
			$bd[$bdnums[2]]{'S'}{'D'} = $D[2];
			$bd[$bdnums[3]]{'S'}{'D'} = $D[3];
		} elsif ($nhands ==4) { # must be 4 W&E's diamonds
			$bd[$bdnums[0]]{'W'}{'D'} = $D[0];
			$bd[$bdnums[0]]{'E'}{'D'} = $D[1];
			$bd[$bdnums[1]]{'W'}{'D'} = $D[2];
			$bd[$bdnums[1]]{'E'}{'D'} = $D[3];
			$bd[$bdnums[2]]{'W'}{'D'} = $D[4];
			$bd[$bdnums[2]]{'E'}{'D'} = $D[5];
			$bd[$bdnums[3]]{'W'}{'D'} = $D[6];
			$bd[$bdnums[3]]{'E'}{'D'} = $D[7];
		} else {
			print "nhands wasn't 2 or 4 when reading a 'D' line!\n";
		}
		next;
	}
	if ($line =~ /^C /) { # someone's clubs - how many bunches?
		@C    = $line =~ /C (\w*)/g;
		$nbunches = 0+@C; 
		# if this is a 2-hand section, these are the 2 bunches of south's clubs
		# if this is a 4-hand section, these are the 8 bunches of W&E or 
		# the 4 bunches of south's clubs
		if ($nbunches == 2 ) { # must be 2 souths' clubs
			$bd[$bdnums[0]]{'S'}{'C'} = $C[0];
			$bd[$bdnums[1]]{'S'}{'C'} = $C[1];
			foreach my $indx (0 .. $nhands-1) { # 2 or 4
				$bdnum = $bdnums[$indx];
				print "reading bd $bdnum\n";
				print "\tN: $bd[$bdnum]{'N'}{'S'}.$bd[$bdnum]{'N'}{'H'}.$bd[$bdnum]{'N'}{'D'}.$bd[$bdnum]{'N'}{'C'}\n";
				print   "W: $bd[$bdnum]{'W'}{'S'}.$bd[$bdnum]{'W'}{'H'}.$bd[$bdnum]{'W'}{'D'}.$bd[$bdnum]{'W'}{'C'}\t";
				print "\tE: $bd[$bdnum]{'E'}{'S'}.$bd[$bdnum]{'E'}{'H'}.$bd[$bdnum]{'E'}{'D'}.$bd[$bdnum]{'E'}{'C'}\n";
				print "\tS: $bd[$bdnum]{'S'}{'S'}.$bd[$bdnum]{'S'}{'H'}.$bd[$bdnum]{'S'}{'D'}.$bd[$bdnum]{'S'}{'C'}\n\n";
			}
		} elsif ($nbunches == 4 and $nhands == 4) { # must be 4 south's clubs
			$bd[$bdnums[0]]{'S'}{'C'} = $C[0];
			$bd[$bdnums[1]]{'S'}{'C'} = $C[1];
			$bd[$bdnums[2]]{'S'}{'C'} = $C[2];
			$bd[$bdnums[3]]{'S'}{'C'} = $C[3];
			foreach my $indx (0 .. $nhands-1) { # 2 or 4
				$bdnum = $bdnums[$indx];
				print "reading bd $bdnum\n";
				print "\tN: $bd[$bdnum]{'N'}{'S'}.$bd[$bdnum]{'N'}{'H'}.$bd[$bdnum]{'N'}{'D'}.$bd[$bdnum]{'N'}{'C'}\n";
				print   "W: $bd[$bdnum]{'W'}{'S'}.$bd[$bdnum]{'W'}{'H'}.$bd[$bdnum]{'W'}{'D'}.$bd[$bdnum]{'W'}{'C'}\t";
				print "\tE: $bd[$bdnum]{'E'}{'S'}.$bd[$bdnum]{'E'}{'H'}.$bd[$bdnum]{'E'}{'D'}.$bd[$bdnum]{'E'}{'C'}\n";
				print "\tS: $bd[$bdnum]{'S'}{'S'}.$bd[$bdnum]{'S'}{'H'}.$bd[$bdnum]{'S'}{'D'}.$bd[$bdnum]{'S'}{'C'}\n\n";
			}
		} elsif ($nhands ==4) { # must be 4 W&E's clubs
			$bd[$bdnums[0]]{'W'}{'C'} = $C[0];
			$bd[$bdnums[0]]{'E'}{'C'} = $C[1];
			$bd[$bdnums[1]]{'W'}{'C'} = $C[2];
			$bd[$bdnums[1]]{'E'}{'C'} = $C[3];
			$bd[$bdnums[2]]{'W'}{'C'} = $C[4];
			$bd[$bdnums[2]]{'E'}{'C'} = $C[5];
			$bd[$bdnums[3]]{'W'}{'C'} = $C[6];
			$bd[$bdnums[3]]{'E'}{'C'} = $C[7];
		} else {
			print "nhands wasn't 2 or 4 when reading a 'C' line!\n";
		}
	}
}

my $dlr ;
my $vul ;
print PBN "% Created from a PDF very cleverly by Rick Garvin\n";
# my $lastbd = $bdnum + $nhands - 1;
my $lastbd = $bdnums[3] ; # last hand better be from a 4-board section!!
print "lastbd = $lastbd\n";

foreach my $bd (1..$lastbd) {
	($dlr, $vul) = dealerVul($bd);
	print PBN "[Board \"$bd\"]\n";
	print PBN "[Dealer \"$dlr\"]\n";
	print PBN "[Vulnerable \"$vul\"]\n";
	my $Whand = $bd[$bd]{'W'}{'S'}.'.'.$bd[$bd]{'W'}{'H'}.'.'.$bd[$bd]{'W'}{'D'}.'.'.$bd[$bd]{'W'}{'C'};
	my $Nhand = $bd[$bd]{'N'}{'S'}.'.'.$bd[$bd]{'N'}{'H'}.'.'.$bd[$bd]{'N'}{'D'}.'.'.$bd[$bd]{'N'}{'C'};
	my $Ehand = $bd[$bd]{'E'}{'S'}.'.'.$bd[$bd]{'E'}{'H'}.'.'.$bd[$bd]{'E'}{'D'}.'.'.$bd[$bd]{'E'}{'C'};
	my $Shand = $bd[$bd]{'S'}{'S'}.'.'.$bd[$bd]{'S'}{'H'}.'.'.$bd[$bd]{'S'}{'D'}.'.'.$bd[$bd]{'S'}{'C'};
	print PBN "[Deal \"W:$Whand $Nhand $Ehand $Shand\"]\n\n";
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


#!/usr/bin/perl -w

use strict;
use File::Basename; # parsing filename & dirname from a full path filespec
use Getopt::Std;

my $debug = 0;
#my $overwrite = 0;
#my $rots = 3;
my $brifiles;

#getopts("odr:f:"); # get 'overwrite' and 'debug' boolean flags, plus 'hand positions' and filelist
#our ($opt_d, $opt_o, $opt_r, $opt_f);
getopts("df:"); # get 'debug' boolean flag, filelist
our ($opt_d, $opt_o, $opt_r, $opt_f);

if ( defined $opt_d ) {
 	$debug = 1 ; print "debug is true\n" ;
 }
#if ( defined $opt_o ) {
# 	$overwrite = 1 ; print "overwrite is true\n" if $debug ;
#}
#if ( defined $opt_r ) {
# 	$rots = 0+$opt_r ; print "rotate hands $rots positions\n" if $debug ;
#}
if ( defined $opt_f ) {
 	$brifiles = $opt_f ; print "list of bri files:",split (/\s+/,$brifiles),"\n" if $debug ;
}


#
# Rotate clockwise the hands in a .bri binary hand record file.
# Pass the .bri file name and the number of positions to rotate the hands, 
# on the command line, and output the rotated, corrected .bri file 
# to the same dir with "corrected" appended to the basename.
#
# Most bri files contain only 3 hands, starting with the north hand, then clockwise 
# around the table.  

# Each BRI hand record is 128 bytes :
# 78 bytes of 39 2-byte "cards" (see table
# below) for a total of 39 words - each word constituting a card. (The
# cards are distributed to N, then E, then S.  The 13 remaining cards go
# to the West hand.)
#
# Next are 32 space characters
# Next are 18 nulls
#
# E.g. 
# 00000000  31 30 31 31 31 33 31 34  32 30 33 30 33 36 33 38  |1011131420303638|
# 00000010  34 31 34 33 34 34 34 36  35 31 30 32 30 34 30 35  |4143444651020405|
# 00000020  31 32 31 35 31 39 32 31  32 34 32 35 32 36 33 37  |1215192124252637|
# 00000030  34 39 35 32 30 33 30 36  31 37 31 38 32 37 33 32  |4952030617182732|
# 00000040  33 34 33 35 33 39 34 30  34 32 34 35 35 30 20 20  |34353940424550  |
# 00000050  20 20 20 20 20 20 20 20  20 20 20 20 20 20 20 20  |                |
# 00000060  20 20 20 20 20 20 20 20  20 20 20 20 20 20 00 00  |              ..|
# 00000070  00 00 00 00 00 00 00 00  00 00 00 00 00 00 00 00  |................|
# 
# North: 10 11 13 14 20 30 36 38 41 43 44 46 51 -> 542.A8.J53.KJT83
# East:  02 04 05 12 15 19 21 24 25 26 37 49 52 -> KJT3.K97432.4.52
# South: 03 06 17 18 27 32 34 35 39 40 42 45 50 -> Q9.JT.A9762.AQ94
# West:  what's left (A876.Q65.KQT8.76)
#
# Two-char card assignment table 
# 01=SA
# 02=SK
# ...
# 13=S2
# 14=HA
# ...
# 26=H2
# 27=DA
# ...
# 39=D2
# 40=CA
# ...
# 52=C2

my @cardface = ('','A','K','Q','J','T','9','8','7','6','5','4','3','2');
	
# Exit codes
my $EXIT_SUCCESS          =   0;
my $EXIT_FILE_ERR         =  -2;

# my ($input_string, @input_list );
my @input_list ;

my $VERSTR = '1.0';

#if (scalar(@ARGV) == 0) {
if (not defined $brifiles ) {
(my $bname = $0) =~ s/.*[\\\/]//;
  
  print "\n  Missing parameter\n";

  print <<"DONE";

  Usage: $bname [-d] [-o] <file(s)>

  -d option enables debug messages to display on STDOUT
  -f option specifies the hand file(s)

	C:>perl $bname <bri_handrecord>

	where bri_handrecord = hand record filename.  Example: 150712a.bri

	Displays a human-readable equivalent to the .bri hand record input file

DONE
  print STDERR "$bname version $VERSTR\n\n\n";
	exit ($EXIT_SUCCESS);

#	print "Enter the file(s) you wish to convert\n";
#	$input_string = <STDIN>;
#	if (not $input_string) {
#		exit ($EXIT_SUCCESS);
#	} else {
#		$input_string =~ s/,/ / ; # convert any , to " "
#		print "File(s) to be converted: $input_string\n";
#	}
}

# $input_string = join " ", @ARGV ;	
@input_list = split /\s+/, $brifiles ;	
if ( $brifiles =~ /\*/ ) { # if used wildcards in input string
	@input_list = glob ("$brifiles") ;
}

# filter non-bri files in case of careless use of wildcard
foreach my $f (@input_list) {
	shift if $f !~ m/.*?\.(BRI|bri)/ ;
}

#print "Input file list:\n", join "\t",@input_list,"\n\n" if $debug;

foreach my $brifile (@input_list) {
	chomp $brifile ; # remove stray <crlf>'s
	next if $brifile !~ m/.*?\.(BRI|bri)/ ;

	my $bri   = basename($brifile);
	$bri      =~ s/\.bri//;
	my $dir     = dirname ($brifile);
	my $outfile = $dir . '\\' . $bri . '_corrected.bri' ;
	my $out;
	
	if ( not -s $brifile ) {
		warn "Invalid brifile: $brifile does not exist or is zero length";
		next;
	}
	open (BRI, "<$brifile") or die "unable to open input file $brifile: $! \n";

	#open (OUT, ">$outfile") or die "unable to open output $outfile: $!\n";
	my %fulldeck ;

	my (%n_hand, %e_hand, %s_hand, %w_hand); #$n_hand{'spades'}="AJT92", etc
	$n_hand{'spades'}=''; $n_hand{'hearts'}=''; $n_hand{'diamonds'}=''; $n_hand{'clubs'}='';
	$e_hand{'spades'}=''; $e_hand{'hearts'}=''; $e_hand{'diamonds'}=''; $e_hand{'clubs'}='';
	$s_hand{'spades'}=''; $s_hand{'hearts'}=''; $s_hand{'diamonds'}=''; $s_hand{'clubs'}='';
	$w_hand{'spades'}=''; $w_hand{'hearts'}=''; $w_hand{'diamonds'}=''; $w_hand{'clubs'}='';
	my ($northhand, $easthand, $southhand, $westhand);
	my $file = <BRI> ; # entire file since there are no 'records'

	# recurse the file by hand, building hashes of individ hands
	for my $handix (0 .. ((stat ($brifile))[7]/128) -1 ) { # num hands in file
		$northhand = substr($file, 0+(128*$handix),26); 
		$easthand  = substr($file,26+(128*$handix),26);
 		$southhand = substr($file,52+(128*$handix),26);
		$westhand = '';

		# populate a full deck, then pull out cards from N,E,S hands to determine
		# the W cards.
		for my $cardn (1..52){
			my $card = sprintf "%02u",$cardn; # '1'->'01'
			$fulldeck{$card}=1; # this card exists in the deck
		}

		$n_hand{'spades'}=''; $n_hand{'hearts'}=''; $n_hand{'diamonds'}=''; $n_hand{'clubs'}='';
		$e_hand{'spades'}=''; $e_hand{'hearts'}=''; $e_hand{'diamonds'}=''; $e_hand{'clubs'}='';
		$s_hand{'spades'}=''; $s_hand{'hearts'}=''; $s_hand{'diamonds'}=''; $s_hand{'clubs'}='';
		$w_hand{'spades'}=''; $w_hand{'hearts'}=''; $w_hand{'diamonds'}=''; $w_hand{'clubs'}='';

		# stuff each known hand with 13 cards, while removing each 
		# known card from the fulldeck, thus finding the west cards
		for my $i (0..12) {
			my $ncard = substr($northhand,2*$i,2); # select a card
			$fulldeck{$ncard}=0; # remove this card from the full deck
			my $ecard = substr($easthand, 2*$i,2);
			$fulldeck{$ecard}=0;
			my $scard = substr($southhand,2*$i,2);
			$fulldeck{$scard}=0;

			# build a human-readable hand, similar to PBN hand syntax
			if    ($ncard - 13 <= 0 ) { $n_hand{'spades'}   .= $cardface[$ncard]  }
			elsif ($ncard - 26 <= 0 ) { $n_hand{'hearts'}   .= $cardface[$ncard-13] } 
			elsif ($ncard - 39 <= 0 ) { $n_hand{'diamonds'} .= $cardface[$ncard-26] }
			else {                      $n_hand{'clubs'}    .= $cardface[$ncard-39] }

			if    ($ecard - 13 <= 0 ) { $e_hand{'spades'}   .= $cardface[$ecard]  }
			elsif ($ecard - 26 <= 0 ) { $e_hand{'hearts'}   .= $cardface[$ecard-13] } 
			elsif ($ecard - 39 <= 0 ) { $e_hand{'diamonds'} .= $cardface[$ecard-26] }
			else {                      $e_hand{'clubs'}    .= $cardface[$ecard-39] }

			if    ($scard - 13 <= 0 ) { $s_hand{'spades'}   .= $cardface[$scard]  }
			elsif ($scard - 26 <= 0 ) { $s_hand{'hearts'}   .= $cardface[$scard-13] } 
			elsif ($scard - 39 <= 0 ) { $s_hand{'diamonds'} .= $cardface[$scard-26] }
			else {                      $s_hand{'clubs'}    .= $cardface[$scard-39] }
		}

		# now fill in the west hand 
		for my $cardn (1..52) {
			my $card = sprintf "%02u",$cardn; # '1'->'01'
			if ($fulldeck{$card} == 1 ) {
				my $wcard = $card;
				$westhand .= $wcard;
				if    ($wcard - 13 <= 0 ) { $w_hand{'spades'}   .= $cardface[$wcard]  } 
				elsif ($wcard - 26 <= 0 ) { $w_hand{'hearts'}   .= $cardface[$wcard-13] } 
				elsif ($wcard - 39 <= 0 ) { $w_hand{'diamonds'} .= $cardface[$wcard-26] }
				else {                      $w_hand{'clubs'}    .= $cardface[$wcard-39] }
			}
		}
		#if ($debug ) {
		# reconstruct the 4 hands in human-readable form
		# spades   A-2 = 01-13
		# hearts   A-2 = 14-26
		# diamonds A-2 = 27-39
		# clubs    A-2 = 40-52
		print "\nBoard ",$handix+1,"\n";
		print "\t";
		print $n_hand{'spades'},'.', $n_hand{'hearts'},'.', $n_hand{'diamonds'},'.',$n_hand{'clubs'},"\n";
		print $w_hand{'spades'},'.', $w_hand{'hearts'},'.', $w_hand{'diamonds'},'.',$w_hand{'clubs'},"\t",
	      	$e_hand{'spades'},'.', $e_hand{'hearts'},'.', $e_hand{'diamonds'},'.',$e_hand{'clubs'},"\n";
		print "\t";
		print $s_hand{'spades'},'.', $s_hand{'hearts'},'.', $s_hand{'diamonds'},'.',$s_hand{'clubs'},"\n";

		%e_hand = ('','');
 		%s_hand = ('','');
		%w_hand = ('','');

		#print "\tRotated $rots position(s)\n\t" if $rots > 0;
		#if ($rots == 3) { # display hands, no output
		#	print "\t";
		#	print $e_hand{'spades'},'.', $e_hand{'hearts'},'.', $e_hand{'diamonds'},'.',$e_hand{'clubs'},"\n";
		#	print $n_hand{'spades'},'.', $n_hand{'hearts'},'.', $n_hand{'diamonds'},'.',$n_hand{'clubs'},"\t",
		#    		$s_hand{'spades'},'.', $s_hand{'hearts'},'.', $s_hand{'diamonds'},'.',$s_hand{'clubs'},"\n";
		#	print "\t";
		#	print $w_hand{'spades'},'.', $w_hand{'hearts'},'.', $w_hand{'diamonds'},'.',$w_hand{'clubs'},"\n";
		#} elsif ($rots == 2) {
		#	print "\t";
		#	print $s_hand{'spades'},'.', $s_hand{'hearts'},'.', $s_hand{'diamonds'},'.',$s_hand{'clubs'},"\n";
		#	print $e_hand{'spades'},'.', $e_hand{'hearts'},'.', $e_hand{'diamonds'},'.',$e_hand{'clubs'},"\t",
		#    		$w_hand{'spades'},'.', $w_hand{'hearts'},'.', $w_hand{'diamonds'},'.',$w_hand{'clubs'},"\n";
		#	print "\t";
		#	print $n_hand{'spades'},'.', $n_hand{'hearts'},'.', $n_hand{'diamonds'},'.',$n_hand{'clubs'},"\n";
		#} elsif ($rots == 1) {
		#	print "\t";
		#	print $w_hand{'spades'},'.', $w_hand{'hearts'},'.', $w_hand{'diamonds'},'.',$w_hand{'clubs'},"\n";
		#	print $s_hand{'spades'},'.', $s_hand{'hearts'},'.', $s_hand{'diamonds'},'.',$s_hand{'clubs'},"\t",
		#    		$n_hand{'spades'},'.', $n_hand{'hearts'},'.', $n_hand{'diamonds'},'.',$n_hand{'clubs'},"\n";
		#	print "\t";
		#	print $e_hand{'spades'},'.', $e_hand{'hearts'},'.', $e_hand{'diamonds'},'.',$e_hand{'clubs'},"\n";
		#}

		#last; #debug one hand is enough to start with
		#}

		# reassemble the N, E & S hands from 3 positions ccw
		#if ($rots == 3) { # display hands, no output
		#	$out = $easthand . $southhand . $westhand ; #corrected hand rotated 3 position cw
		#} elsif ($rots == 2) {
		#	$out = $southhand . $westhand . $northhand;
		#} elsif ($rots == 1) {
		#	$out = $westhand . $northhand . $easthand ;
		#} elsif ($rots == 0) {
		#	$out = $northhand . $easthand . $southhand; # uncorrected 
		#}

		#$out .= ' ' x 32;  # 32 spaces
		#$out .= "\0" x 18; # 18 nulls
		#print OUT $out unless $rots == 0 ;
		last if $debug ;
	}
	close BRI;
	#close OUT;
}


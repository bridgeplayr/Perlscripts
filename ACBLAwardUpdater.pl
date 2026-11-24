#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Std;
use XML::Simple;
use File::Basename;
use Cwd 'abs_path';

# 09-01-2016 - Ver 1.0
#
# Modify the .TXT file of results produced by rg.pl to substitute the correct
# ACBL awards (usually boosted), plus add awards for pairs/teams which were
# not produced by ACBLscore.exe, but which were added by ACBL by the
# Live-For-clubs software.  
# 	- Added awards are almost always for a 2-pair C strat which previously was
# 		too small to create awards for, but ACBL changed the depth-of-award
# 		formula from INT(40% of strat size), to ROUND(40% of strat size) for
# 		award.  So previously, 40% of a 2-pair strat = 0.8 -> No award, but now,
# 		0.8 is rounded up to 1 -> 1 pair gets an award.  This script will add that
# 		award, plus indicate a 'reason', like (SC) or (OC).
#
#	One argument is needed - the XML results file downloaded from ACBL's Live
#	For Clubs website.  From this file, open the TXT results file-to-be-modified.
#	Acquire the correct awards from the XML file:
#
# XML struct description
# 	'PAIR_NUMBER' => [ '3' ],
#  	...
#	PARTICIPANTS => [
#		{
#			PAIR => {
#				PAIR_NUMBER => ['1'],
#				ACBL_SCORE_CALC_MASTER_POINTS => [ 
#					{ 'TYPE' => 'Event',
#					  'MASTER_POINT_TYPE' => [ 'Black' ],
#					  'MASTER_POINTS_AWARDED' => [ '1.06' ],
#						}
#					{ 'TYPE' => 'Event',
#					  'MASTER_POINT_TYPE' => [ 'Red' ],
#					  'MASTER_POINTS_AWARDED' => [ '1.06' ]
#						}
#					],
#				DIRECTION   => ['NS'],
#				PLAYER	  => [
#					{ PLAYER_NAME => ['last, first'], 
#										NATIONAL_ID_NUMBER => ['1782185'], ... },
#				   	 ...
#				]
#			}
#		}
#	]
#		...
#
# Create data structs for both pairs and teams:
# sub extract_pairs_for_section {
#
#		push @awards, {
#			award => $awd->{MASTER_POINTS_AWARDED}[0],
#			color => $color,
#		};
#
# 	push @pairs, {
#			pair_num  => $pair->{PAIR_NUMBER}[0],
#		 	score     => $pair->{TOTAL_SCORE}[0],
#			direction => substr($pair->{DIRECTION}[0] // '', 0, 1),
#			awards  	=> \@awards,
#			atype			=> $atype,
#			stratnum  => $stratnum,
#			strat			=> $strat,
#			place			=> $place,
#			secid			=> $secid,
#		};
#
#
#
# sub extract_teams_for_section {
#
#		push @players, {
#			name   => $name,
#			awards => \@awards,
#		};
#			
#		push @awards, {
#			award => $awd->{MASTER_POINTS_AWARDED}[0],
#			color => $awd->{MASTER_POINT_TYPE}[0],
#		};
#
#		push @teams, {
#			team_id => $team_id,
#			players => \@players,
#		};
#	}
#	
#	Finally, read the TXT file; identify the lines containing awards, and
#	change/add awards as determined by the XML file.  Cf. sub update_pair_awards 
#	and sub update_team_awards 
#
#
#
#
#
# 10-11-2016 - Ver 1.1
# 	Tweak to the match statement inside sub update_pair_awards() used to
# 	locate a pair entry in a table like:
#                                                strat
#                                                  |
#                                                  V
#9 Pat Moore              Janice Boger             B   .     .     .  
#10  Fairchild        Clifford Fairchild           C   .     .     .  
#  ^^ unexpected extra space because this entry had no first name
#
# 	WAS: next unless ( $line =~ /^\s{0,1}(\d+)\s\w+/ ) {
# 	                                          ^^ expected single space after pnum
# 	IS:  if ( $line =~ /^\s{0,1}(\d+)\s+\w+/ ) {
# 	                                 ^^^ allow multiple spaces after pnum
#
#			$pair_num = $1;          # $1 is guaranteed to be set here
#
#			# Additional check for the strat string on the player entry line 
#			# verifying it's a player line. 
#			next unless substr($line, $Flt_col, 3) =~ /^\s[A-Z]\s$/;
#			...
#
#  REASON:
# 	When an entry's player-number is not provided, the TXT file shows only a
# 	last name for that player, with a single space for the first name.  This
# 	violated the expectation in the match for a SINGLE space following the
# 	pair number and the player's first name.
#
#  
#############################################################
my $Version = '1.1';

my $EMPTY_TXT_FILE = 2;
my $RESCORED_GAME  = 3;
my $UNKNOWN_EVENT  = 4;

our %opts;
getopts('d:', \%opts);  # call getopts BEFORE using @ARGV
our $DIAG = $opts{d} // 1; # default
our $has_overalls;

# ------------------------------------------------------------
# Script name + path helpers
# ------------------------------------------------------------
(my $bname = $0)	  =~ s/.*[\\\/]//;	 # basename of script
(my $SCRIPTPATH = $0) =~ s/[^\\\/]*$//;	# directory of script

# ------------------------------------------------------------
# Usage message if no args
# ------------------------------------------------------------
if (@ARGV == 0) {

	warn "\n  Missing parameter(s)\n";

	warn << "DONE";

Usage: $bname [options] <XML file(s) or wildcard>
	Version: $Version

	-	Read ACBL xml file(s) describing a club game(s) 
	-	Identify the authoritative ACBL awards.  
	-	For each event and each section of that club game, 
		-	open the associated already-existing .TXT file 
		-	Replace the (incorrect) awards in the .TXT file with the 
			correct award(s) from the XML file.  
		-	Write the corrected .TXT file to a subfolder named .Corrected  
			-	subfolder .Corrected is created if it does not already exist.

Options:
  -d <num>	Debug level 0:2 (default = 1)

Examples:
  $bname *.xml
  $bname *\*.xml
  $bname 260721A.xml -d 2

DONE

	exit(-1);
}

# ------------------------------------------------------------
# Expand wildcard or accept explicit filenames
# ------------------------------------------------------------
my $filelist = join ' ', @ARGV;
my @xmlfiles;

if ($filelist =~ /\*/) {
	@xmlfiles = glob($filelist);
} else {
	@xmlfiles = @ARGV;
}

my $batch = @xmlfiles > 1;

# ------------------------------------------------------------
# Main loop over XML files
# ------------------------------------------------------------
FILE: foreach my $xmlfile (@xmlfiles) {

	# print STDERR "\n=== Processing XML file: $xmlfile ===\n";
	diag (2, "\n\t=== Processing XML file: $xmlfile ===\n");
	
	# 1. Identify basename + section (long or short filename)
	my $fullxml = abs_path($xmlfile);
	my ($dirpath, $basename, $MAE) = parse_xml_filename($fullxml);
	$has_overalls = 0;

	# 2. Load XML
	my $xml = XML::Simple->new(ForceArray => 1)->XMLin($fullxml);


	# Loop over events
	foreach my $event (@{ $xml->{EVENT} }) {

		my $event_type				= $event->{EVENT_TYPE};
		my $event_description = $event->{EVENT_DESCRIPTION}[0];
		# diag(1, "EVENT_DESCRIPTION=[$event_description]");

		# Loop over sessions (usually one, but XML allows multiple)
		foreach my $session_block (@{ $event->{SESSION} }) {

			# Loop over sections
			foreach my $section (@{ $session_block->{SECTION} }) {

				my $section_id = $section->{SECTION_ID};
				my $gameid = "${basename}${MAE}${section_id}";

				# Build TXT filename PER SECTION
				my $txtfile 			= "${gameid}.TXT";
				my $fulltxtfile 	= "$dirpath$txtfile";

				my @txt_lines = read_txt_file($fulltxtfile);
				if (!@txt_lines) {
					if ($batch) {
						diag(0, "Empty TXT file $txtfile — skipping\n");
						next FILE ;   # continue to next XML file
					} else { # processing single file 
						exit $EMPTY_TXT_FILE ; # parent detects failure
					}
				}

				# Acquire "RATING>" string from TXT file and
				# while you're rooting around inside TXT, set flag $has_overalls
				my $rating = '';
				my $index = 0;

				foreach my $tline (@txt_lines) {
					if ($tline =~ /RATING>([^|]*)\|/) {
						$rating = $1;
					}
					if ($tline =~ /PAIRS IN STRAT/) {
						my $next_line = $txt_lines[$index + 1];
						if ($next_line =~ /Overall/i) {
							$has_overalls++;
						}
						last;   # no need to scan further
					}
					$index++;
				}

				diag(1, "\n\tUpdating awards in TXT file from XML file\n");
				diag(1, "\tEvent: $event_description\tScn: $section_id \tRating: $rating\n");

				# Build corrected output filename PER SECTION
				my $corrected_dir = "$dirpath/Corrected";
				mkdir $corrected_dir unless -d $corrected_dir;
				my $corrected_file = 
					"$corrected_dir/${basename}${MAE}${section_id}.TXT";

				if ($event_type eq 'PAIRS') {
					my @pairs = extract_pairs_for_section($section);
					my @updated = 
						update_pair_awards($txtfile, \@txt_lines, \@pairs);
					
					# If sub returned empty list -> outdated TXT file
					if (!@updated) {
						if ($batch) {
							diag(0, "Cannot update $txtfile.  Probably rescored.\n");
							diag(0, "\t\t\t\t     Suggest you run rg.pl on new .aca file.\n");
							diag(0, "Skipping possibly rescored $txtfile.\n");
							next FILE ;   # continue to next XML file
						} else { # processing single file 
							exit $RESCORED_GAME; # parent detects failure
						}
					}
					write_txt($corrected_file, \@updated);
				}
				elsif ($event_type eq 'TEAMS') {
					my @teams = extract_teams_for_section($event);
					my @updated = 
						update_team_awards($txtfile, \@txt_lines, \@teams);
					
					# If sub returned empty list -> outdated TXT file
					if (!@updated) {
						if ($batch) {
							diag(0, "Cannot update TXT file - Probably rescored.\n");
							diag(0, "Skipping possibly rescored $txtfile.\n");
							next FILE ;   # continue to next XML file
						} else { # processing single file 
							exit $RESCORED_GAME; # parent detects failure
						}
					}
					write_txt($corrected_file, \@updated);
				}
				else {
					# Unrecognized Game type: not PAIRS, nor TEAMS
					diag(0, "Skippng EVENT_TYPE '$event_type'.\n");
					if ($batch) {
						next FILE ;   # continue to next XML file
					} else { # processing single file 
						exit $UNKNOWN_EVENT; # parent detects failure
					}
				}
			} # section loop
		} # session loop
	} # event loop
	# print "\n\t=== Finished Processing XML file: $xmlfile ===\n";
	diag(2, "\n\t=== Finished Processing XML file ===\n");
} # xmlfile loop
exit;

# -------------------------
# Subroutines
# -------------------------

sub diag {
	my ($level, $msg) = @_;
	return if $level > $DIAG;
	# print "$msg\n";
	print "$msg"; # omit \n
}

sub read_txt_file {
	my ($txt_filename) = @_;

	open my $fh, '<', $txt_filename
	or do {
		warn "Cannot open TXT file '$txt_filename': $!";
		return;
	};

	my @lines = <$fh>;
	close $fh;

	return @lines;
}

sub find_award_column {
	my (@lines) = @_;

	foreach my $line (@lines) {
		if ($line =~ /Awards/) {
			my $award_col = index($line, 'Awards');
			my $Flt_col 	= index($line, 'Flt');
			return ($award_col, $Flt_col);
		}
	}

	die "Could not find Awards column in TXT file";
}

sub is_pair_continuation_line {
  my ($line, $award_col) = @_;

	# Blank line or too short → cannot be continuation
	return 0 if !defined($line) || $line =~ /^\s*$/;
	return 0 if length($line) <= $award_col;
	# NEW case - When adding award for pair with no TXT award but XML award,
	# the next line will be the next pair line \s*\d+\s+
 	return 0 if ( $line =~ /^\s{0,1}(\d+)\s\w+/ );

	# Identify the award field safely
	my $field = substr($line, $award_col, 20);

  # Must contain an award
  return 0 unless $field =~ /\d+\.\d+/;

  # Everything BEFORE the award column must be blank
  my $prefix = substr($line, 0, $award_col);
  return $prefix =~ /^\s*$/;
}

sub update_pair_awards {
	my ($txtfile, $lines_ref, $pairs_ref) = @_;

	my @lines = @$lines_ref;
	my @pairs = @$pairs_ref;

	#######################################################################		
	# 1) Identify movement type so we can assemble the full pair_id with dir
	#######################################################################		
	my $movement = $pairs_ref->[0]{direction} ? 'MITCHELL' : 'ONEWINNER';
	my $dir = ''; # assume ONEWINNER

	# my $award_col = find_award_column(@lines);
	my ($award_col, $Flt_col) = find_award_column(@lines);
	# print "award_col=$award_col Flt_col=$Flt_col\n"; #dbug
	my $pair_cntr = 0;
	my $txt_pair;

LINE: 
	for my $line_idx (0 .. $#lines) {

		my $line = $lines[$line_idx];

		#######################################################################		
		# 2) Identify pairs
		# Identify direction if Mitchell
		#######################################################################		
		if ($line =~ /SECTION>\s+\w+\s+(\w)-\w/) {
			$dir = $1;
		}

		#######################################################################		
		# 2a) Identify each pair
		#
		# Only treat a line as a pair line if BOTH conditions are true:
    # 1) It starts with an optional space, a pair number, spaces, and a word
    # 2) The Flt column contains " <Strat> " (space, uppercase letter, space)
		#
		# 2b) Acquire score: 
		# 	first string matching "(\d+\.\d\d)  \d+\.\d\d  " on player line
		#######################################################################		

		my ($pair_num, $score, $award_field);
		my ($txt_award, $txt_award_suffix) = (undef, undef);

		# if ( $line =~ /^\s{0,1}(\d+)\s+\w+/
		#   	 && substr($line, $Flt_col, 3) =~ /^\s[A-Z]\s$/ ) {
		if ( $line =~ /^\s{0,1}(\d+)\s+\w+/ ) {

			$pair_num = $1;          # $1 is guaranteed to be set here
			# print "\n Found pair $pair_num in\n$line\n"; # debug only

			next unless substr($line, $Flt_col, 3) =~ /^\s[A-Z]\s$/;

			$txt_pair = $pair_num.$dir ;
			$pair_cntr++;
			($score) = $line =~ /(\d+\.\d{2})  \d+\.\d{2}  /;


			#######################################################################		
			# 3) Identify TXT award field (sometimes empty)
			#######################################################################		
			# $award_field = substr($line, $award_col, 20);
			$award_field = substr($line, $award_col );

			#######################################################################		
			# 3a) Identify TXT award amt, TXT award color+reason (if existing)
			#######################################################################		
			($txt_award, $txt_award_suffix) = (undef, undef);

			if ($award_field =~ /(\d+\.\d+)(.*)$/) {
				($txt_award, $txt_award_suffix) = ($1, $2 || undef);
			}
		} else {
			next LINE;
		}	

		#######################################################################		
		# 3b) Find matching XML pair and retrieve XML award(s), if any. 
		# Then sort by color priority.  (NAP, IMG)
		#######################################################################		

		my ($pair);
		if ($movement eq 'ONEWINNER') {
			($pair) = grep { $_->{pair_num} == $pair_num } @pairs;
		} else {
		 Mitchell: # match both pair number AND direction
				($pair) = grep {
				$_->{pair_num} == $pair_num &&
				$_->{direction} eq $dir
			} @pairs;
		}

		# !!!! warn if $pair not found;
		if (!$pair) { 
			diag (0, "Failed to find pair $txt_pair in XML file!\n");
			next FILE;
		}
		
		my @xmlawards = @{ $pair->{awards} || [] };

		# Sort XML awards by color priority for e.g. (NAP), Ad Hoc or Goldust
		
		my %priority = (
				Gold   => 1,
				Red		 => 2,
				Silver => 3,
				Blk		 => 4,
		);

		# Sort XML awards by priority
		my @sorted = sort {
				$priority{$a->{color}} <=> $priority{$b->{color}}
		} @xmlawards;

		#######################################################################		
		# 4) Analyze 2 award mismatch cases:
		# 	1)	XML nothing, TXT file has award(s) => TXT file is out-of-date QUIT
		# 	2)	XML has award(s), TXT nothing: 
		# 			if XML-score = TXT-score, then update as usual 
		# 			else BAIL because game has been rescored.
		# 		
		#######################################################################		

		if (@sorted == 0 && defined $txt_award) {
			diag (0, "\t\t\t\t!!!!  Mismatch! No XML award, but TXT has award.  Game has been rescored so awards are out-of-date!\n");
			diag (0, "\t\t\t\tSkipping out-of-date TXT file.\n");
			return (); # empty-handed, and let the caller know you got a problem
		}

		if ($score != $pair->{score} ) {
			diag (0, "\t\t\t\t !!!!   Score mismatch between TXT file and XML file!\n");
			diag (0, "\t\t\t\t     Skipping out-of-date TXT file.\n");
			diag (0, "\t\t\t\t     Suggest you run rg.pl on new .ACX file.\n");
			return (); # empty-handed, and let the caller know you got nuthin'
		}
		# Possible non-fatal award mismatch: no TXT award, but XML award.
		# This may be due to more generous rules for awards.  If TXT score
		# == XML score, proceed to update; else bail out as above. 

		if ( (@sorted > 0 && (!defined $txt_award || $txt_award =~ /^\s*$/)) ) {
			print "Found XML award but no TXT award\n";
			#	if ($score == $pair->{score} ) {
				$txt_award = 0.0; # avoid unintialized value later ...
				$txt_award_suffix = ''; # avoid unintialized value later ...
		}

		########################################################################		
		#  Prepare for award update
		#  	Identify TXT color (if existing)
		#######################################################################		
		my ($txt_color) = $award_field =~ /(Blk|Red|Silver|Gold)/i;

		my $msgAward = $award_field;
		chomp $msgAward;
		$msgAward =~ s/^\s+// ;
		my $matchmsg = $msgAward 
			?  ($txt_color 
					?  "$msgAward $txt_color" 
					:  "$msgAward") 
			: "(no TXT award)";

		diag (2, "TXT: Found pair $txt_pair: $matchmsg\n");


		################################################################################
		### 5) Update TXT file with XML award(s) - three cases
		#
		#		5a) @sorted==1  Easy.  Replace the decimal value with XML award amt
		#    3 xxx yyy A    1     .     .    101.50  60.42  1.60(A) 
		#
		#		5b) @sorted==2  Award on two line.
		#					1st line, replace entire award field with 1st xml_award
		#					2nd line, if exists, modify similarly with 2nd xml_award, or 
		#										create second line; append 2nd xml_award+txt_award_suffix (if any)
		#
		#		5c) @sorted==3  IMG.  Section winners earn 1.0 Gold + R/B
		#		                Example:
		#		 Section winner award Gold + R/B
		#		 2 xxx yyy B   1     1     .   |   1     1     .   1459.13  54.04  1.00Gold
		#                                                                      1.81R/B 
		#		 Non-section winner award Red + Blk
 		# 	 6 xxx yyy C   .     3     .   |   .     3     1   1345.50  49.83  0.50Red 
		#                                                                      0.50Blk 
		#   Single award: Black or Silver
		# 	if (@sorted==1) 
		# 	{ # 1 line; [Reg club game, or STaC/prog sctnl] 
		#
		# 		replace award amt # ignore color. "Silver" unnecessary to add
		# 		announce
		# 		next LINE; # yer done. 
		#
		#   } # @sorted==1
		#
		#   Multiple awards
		#   elsif	(@sorted>1) 
		#   { # 2 lines: 1st=[Gold|Red|Silver] 2nd=Blk 
		#
		#   	# line 1 -- check for IMG Gold => line 2 must sum of Red & Black "R/B"
		#
		# 		new $award_field: $first->{award} . $first->{color} . $txtsuffix 
		# 		Stuff new $award_field in $line1
		#
		#   	# line 2 -- modify existing or insert; if line1 color=Gold, combine R+B
		#
		# 		if (is_pair_continuation_line(line+1),award_col) # pair_contin_line(line+1)=true
		# 		{
		# 			new $contin_field = $second->{award} . $second->{color} . $txtsuffix 
		# 			stuff new $contin_field in $contin_line
		# 			announce
		# 		} 
		#
		# 		else # not line contin; must be a split-award-bonus-game -> add new line 
		# 		{ 
		# 			insert (splice) a line padded with spaces up to the Award_col 
		# 			append 3 terms: $second->{award} . $second->{color} . $txtsuffix 
		# 		}
		#
		# 		announce
		# 		next LINE; # yer done. 
		#
		# 	} # @sorted>1
		#
		#######################################################################

		my $update_msg;
		my $first  = $sorted[0];   							 # highest color award hashref
		my $second = $sorted[1] if @sorted > 1;  # next lowest 
		my $third  = $sorted[2] if @sorted > 2;  # lowest award s/b (Blk) 

		my ($old, $new);
		if (scalar @sorted==1) { # Reg club game, or STaC/prog sctnl

			# never add color for a single-color award
			
			if ($award_field =~ /^\s*$/) { # because TXT absent

				$old = '0.00(--)'; # Prettify
				diag (1, "Inserting missing TXT award and place and reason\n");

				my $strat		= $pair->{strat};
				my $SO			= substr($pair->{atype},0,1); # Section/Overall
				my $suffix	= "(${SO}${strat})"; # eg. (SC)

				# num spaces after A in Awards for the first digit of award value
				my $spacing = $has_overalls ? '  ' : ' ' ;

				$award_field = "$spacing$first->{award}$suffix\n";
				$lines[$line_idx] = insert_placement($lines[$line_idx], $pair);

			} else { # simply update the award

				$old = "$txt_award$txt_award_suffix" ;
				$old =~ s/^\s*//; # trim
				$old =~ s/\s*$//; # trim
				$award_field =~ s/(\d+\.\d+)/$first->{award}/;
			}

			substr($lines[$line_idx], $award_col, 20) = $award_field;

			($new = $award_field) =~ s/^\s*//; # trim
			$new =~ s/\s*$//; # trim

			$update_msg = "\t\tUpdated: pair $pair_num$dir old= $old  new= $new";

			if ($new ne $old) { # add diff indicator
				$update_msg .= " <--\n" ;
				diag(1, $update_msg);
			}

			next LINE;
		}
		elsif (@sorted > 1) 
		{ # 2 lines: 1st=[Gold|Red|Silver] 2nd=Blk if NAP, else R/B if IMG

			# line 1
			# get old TXT award - must add first-line color if absent -
			# e.g. split-award game where orig award had no color
			my $newline1wcolor = $first->{award} . $first->{color};

			if ($award_field =~ /^\s*$/) { # because TXT awd absent

				# Don't allow suffix for multi-color awards
				diag (1, "Inserting missing TXT award and place\n");
				$award_field = "  $newline1wcolor\n";
				$lines[$line_idx] = insert_placement($lines[$line_idx], $pair);

			} else {

				if (!$txt_color) {
					#	Cannot simply subst AwardColor string for the numbers, since that leaves e.g (A)
					$award_field = "  $newline1wcolor\n";
				} else {
					$award_field =~ s/(\d+\.\d+)/$first->{award}/; # update award only
				}
			} 

			substr($lines[$line_idx], $award_col, 20) = $award_field;

			# line 2 -- modify existing or insert 
			### Continuation line handling - IMG is special
			my $cont_idx = $line_idx + 1;
			my ($c_xml_award, $c_xml_color, $cfield); 

			# modify existing continuation line
			if (is_pair_continuation_line($lines[$cont_idx], $award_col) )
			{
				# get old TXT award
				$cfield = substr($lines[$cont_idx], $award_col, 20);
				my ($c_txt_award) = $cfield =~ /(\d+\.\d+)/;
				my ($c_txt_color) = $cfield =~ /(Blk|Red|Silver|Gold|R\/B)/i;

				# IMG check: if $first->{color} eq 'Gold', 
				# then combine $second->{award} + $third->{award} and 
				# change $second->{color} (preumably from 'Red') to 'R/B' (No suffix)
				if ( $first->{color} eq 'Gold' )
				{
					$c_xml_award = $second->{award} + $third->{award};
					$c_xml_color = 'R/B'; 
					$cfield =~ s/(\d+\.\d+)/$c_xml_award/; 
				} else { # not IMG; prolly NAP
					$c_xml_award = $second->{award};
					$c_xml_color = $second->{color};
					$cfield =~ s/(\d+\.\d+)/$second->{award}/; 
				}
				#print "award_col=$award_col\n"; #dbug
				substr($lines[$cont_idx], $award_col, 20) = $cfield;

				$old = "$txt_award$txt_award_suffix" ;
				$new = "$first->{award}$first->{color}";

				$update_msg = "\t\tUpdated: pair $pair_num$dir old= $old  new= $new";

				if ($new ne $old) { # add diff indicator
					$update_msg .= " <--\n" ;
					diag(1, $update_msg);
				}
				#$update_msg .= "\n";


				$old = "$c_txt_award$c_txt_color";
				$new = "$c_xml_award$c_xml_color";

				my $update_msg2 = "\t         contin    old= $old   new= $new";
				if ($new ne $old) { # add diff indicator
					$update_msg2 .= " <--\n" ;
					diag(1, $update_msg2);
				}
			} 
			else # not line contin; must add new line: split-award-bonus-game
					 # or added award by new rule
			{ 
				# Insert continuation line, use line 1 as model

				#print "award_col=$award_col\n"; #dbug
				my $first_decimal = index($award_field, '.');
				my $indent = $award_col + $first_decimal -1 ;

				#} else { # NEW case of added XML award where none existed
					#$first_decimal = $award_col + 2; # I hope
					#$indent = $award_col + $first_decimal -1;
					#}

				# Do not add (A) or (SA) suffix in player table.
				my $cont_line = (' ' x $indent)
											. $second->{award}
											. $second->{color}
											. "\n";
				splice @lines, $cont_idx, 0, $cont_line;

				$update_msg = "Updated: pair $pair_num$dir old=$txt_award$txt_award_suffix\n";
				diag(0, $update_msg);
				diag(0, "        new first:  $first->{award} $first->{color}\n");
				diag(0, "           second:  $second->{award} $second->{color}\n");
			}
			next LINE;

		} # @sorted > 1
	} # lines loop

#	DEBUG LOOP
# for my $i (0 .. $#pairs) {
# 			warn "[$i] pair_num=", ($pairs[$i]{pair_num} // 'undef'),
# 					 " place=", ($pairs[$i]{place} // 'undef'), "\n";
# 	}
	
	# Finished TXT file looping
	# Final stall check: TXT ended early
	if ($pair_cntr < @pairs) {
		# warn "!! TXT traversal ended early: matched $pair_cntr of 0+@pairs pairs\n";
		warn "!! TXT traversal ended early: matched $pair_cntr of ",0+@pairs," pairs\n";
		warn "!! Last TXT pair processed: $txt_pair\n";
		warn "!! Last XML pair processed: $pairs[-1]{pair_num}$pairs[-1]{direction}\n";
		
		die "STALL: TXT traversal ended early. Expected "
			. scalar(@pairs) . " pairs, but only matched $pair_cntr.\n";
	}

	return @lines;
}

sub parse_xml_filename {
    my ($xmlfile) = @_;

		my $fullpath = abs_path($xmlfile);
		# We mainly need $dirpath.  We'll derive correct $basename next.
    my ($basename, $dirpath, $ext) = fileparse($fullpath, qr/\.xml$/);

		# Derive correct basename from two possible xml filename formats:
		# 1) 1705698508-cjmEQoXCoj@240119.ACM.xml
		# 2) 260714A.xml
		my ($trunc,$MAE);
		if ($basename =~ /\@(\d{6})\.AC([A-Z])/i) {
			$trunc 		= $1;
			$MAE  = uc($2);
		}
		elsif ($basename =~ /(\d{6})([A-Z])/i) {
			$trunc 		= $1;
			$MAE  = uc($2);
		} else {
			warn "XML file $xmlfile not formatted correctly\n";
		}

    return ($dirpath, $trunc, $MAE);
}

sub write_txt {
	my ($txt_filename, $lines_ref) = @_;

	open my $fh, '>', $txt_filename
		or die "Cannot write to '$txt_filename;': $!";

	foreach my $line (@$lines_ref) {
		print $fh $line;
	}

	close $fh;

	diag(1, "\n\tWrote corrected TXT: $txt_filename\n");
}

sub normalize_name {
	my ($raw) = @_;

	# Remove leading/trailing whitespace
	$raw =~ s/^\s+|\s+$//g;

	# If it looks like "Last, First"
	if ($raw =~ /^([^,]+),\s*(.+)$/) {
		my ($last, $first) = ($1, $2);
		return "$first $last";
	}

	# Otherwise return unchanged
	return $raw;
}

sub extract_pairs_for_section {
	my ($section) = @_;

	my $participants = $section->{PARTICIPANTS}[0];

	my @pairs;

	for my $pair (@{ $participants->{PAIR} }) {

		# Next block needed only for rare case when XML contains an
		# award whereas TXT has none for this pair
		my $ainfo = $pair->{CALCULATED_AWARD_INFO}[0];

		my $atype  = $ainfo->{AWARD_TYPE}[0];          # "Section" or "Overall"
		my $stratnum = $ainfo->{AWARD_STRAT_NUMBER}[0];  # "3"
		my $strat  = $ainfo->{AWARD_STRAT_LABEL}[0];   # "C"
		my $place  = $ainfo->{PLACE_IN_GROUP}[0];      # "1"
		my $secid  = $ainfo->{AWARD_SECTION_ID}[0];    # "A"
		# when you return, you oughta check whether above $secid matches your 
		# $section_id.  Just sayin'

		my @awards;

			# Cater to 3 cases:
			# 1) No Award 
			# 2) one Award block, hashref 
			# 3) >1 Award block, Arrayref
		my $mp = $pair->{ACBL_SCORE_CALC_MASTER_POINTS};

		my @mp_blocks =
					!defined $mp			  ? ()
				: ref($mp) eq 'ARRAY'	? @$mp
				: ref($mp) eq 'HASH'	? ($mp)
				:							 					();
				

	# for my $awd (@{ $pair->{ACBL_SCORE_CALC_MASTER_POINTS} || [] }) {
		for my $awd (@mp_blocks) {
			next unless $awd->{TYPE} eq 'Event';

			my $color = $awd->{MASTER_POINT_TYPE}[0];
			$color = 'Blk' if $color eq 'Black';

			push @awards, {
				award => $awd->{MASTER_POINTS_AWARDED}[0],
				color => $color,
			};
		}

		push @pairs, {
			pair_num  => $pair->{PAIR_NUMBER}[0],
		 	score     => $pair->{TOTAL_SCORE}[0],
			direction => substr($pair->{DIRECTION}[0] // '', 0, 1),
			awards  	=> \@awards,
			atype			=> $atype,
			stratnum  => $stratnum,
			strat			=> $strat,
			place			=> $place,
			secid			=> $secid,
		};
	}

	return @pairs;
}

sub extract_teams_for_section {
	my ($event) = @_;

	my @teams;

	my $participants = $event->{SESSION}[0]{PARTICIPANTS}[0];

	for my $team (@{ $participants->{TEAM} }) {

		my $team_id = $team->{TEAM_ID};
		my @players;

		for my $player (@{ $team->{PLAYER} }) {

			my $name = normalize_name($player->{PLAYER_NAME}[0]);

			my @awards;

			for my $awd (@{ $player->{ACBL_SCORE_CALC_MASTER_POINTS} }) {
				next unless $awd->{TYPE} eq 'Event';

				push @awards, {
					award => $awd->{MASTER_POINTS_AWARDED}[0],
					color => $awd->{MASTER_POINT_TYPE}[0],
				};
			}

			push @players, {
				name   => $name,
				awards => \@awards,
			};
		}

		push @teams, {
			team_id => $team_id,
			players => \@players,
		};
	}

	return @teams;
}

sub find_team_award_columns {
	my (@lines) = @_;

	my $header;
	for my $line (@lines) {
		if ($line =~ /Points/) {
			$header = $line;
			last;
		}
	}

	die "Cannot find Points header\n" unless $header;

	my $left_col  = index($header, 'Points') - 1;

	my $right_col = rindex($header, 'Points') - 1;

	return ($left_col, $right_col);
}

sub is_team_continuation_line {
	my ($line, $award_col) = @_;

	my $field = substr($line, $award_col, 8);

	return 1 if $field =~ /\d+\.\d+/;
	return 0;
}

sub update_team_player_award {
	my ($lines, $line_idx, $award_col, $player) = @_;

	my @awards = @{ $player->{awards} };
	return unless @awards;

	my $plname = $player->{name};
	# Main award
	my ($origawd, $newawd, $corigawd, $cnewawd);
	my $field = substr($lines->[$line_idx], $award_col, 8);
	($origawd) = $field =~ /(\d+\.\d+)/;
	($newawd)  = $awards[0]{award};
	$field =~ s/(\d+\.\d+)/$awards[0]{award}/;
	substr($lines->[$line_idx], $award_col, 8) = $field;

	$corigawd = $cnewawd = '';
	# possible Continuation award (second color)
	if ($awards[1]) {
		my $cont_idx = $line_idx + 1;

		if ($cont_idx <= $#$lines && 
			is_team_continuation_line($lines->[$cont_idx], $award_col)) {

			my $cf = substr($lines->[$cont_idx], $award_col, 8);
			($corigawd) = $cf =~ /(\d+\.\d+)/;
			($cnewawd)  = $awards[1]{award};
			$cf =~ s/(\d+\.\d+)/$awards[1]{award}/;
			substr($lines->[$cont_idx], $award_col, 8) = $cf;
		}
	}
	$origawd = "$origawd $corigawd";

	my $update_msg = "Updated: player $plname \n\t\told awd= $origawd\n";
	diag(0, $update_msg);
	diag(0, "\t\tnew awd= $awards[0]->{award} $awards[0]->{color}\n");
	diag(0, "\t  secondary awd= $awards[1]->{award} $awards[1]->{color}\n") 
		if $awards[1];
}

sub update_team_awards {
	my ($txtfile, $lines_ref, $teams_ref) = @_;

	my @lines = @$lines_ref;
	my @teams = @$teams_ref;

	my ($left_col, $right_col) = find_team_award_columns(@lines);

	for my $line_idx (0 .. $#lines) {

		my $line = $lines[$line_idx];

		next unless $line =~ /^\s{0,2}(\d+)\s+/;
		my $team_id = $1;
		my $update_msg = "\nUpdating team $team_id\n";
		diag(0, $update_msg);

		my ($team) = grep { $_->{team_id} == $team_id } @teams;
		next unless $team;

		my @players = @{ $team->{players} };

		# Players 1 & 2
		update_team_player_award(\@lines, $line_idx-2, $left_col,  $players[0]);
		update_team_player_award(\@lines, $line_idx-2, $right_col, $players[1]);

		# Players 3 & 4
		update_team_player_award(\@lines, $line_idx,   $left_col,  $players[2]);
		update_team_player_award(\@lines, $line_idx,   $right_col, $players[3]);

		# Player 5 (left)
		if ($players[4]) {
			update_team_player_award(\@lines, $line_idx+2, $left_col, $players[4]);
		}

		# Player 6 (right)
		if ($players[5]) {
			update_team_player_award(\@lines, $line_idx+2, $right_col, $players[5]);
		}
	}

	return @lines;
}

# this is probably unnecessary since ACBL's XML still uses the original 
# calculation from ACBLscore.
sub update_img {
	my ($xmlawardsref, $txt_award_suffix, $line);
	my @xmlawards = @$xmlawardsref; 

	my ($gold) = grep { $_->{color} eq 'Gold' } @xmlawards;
	my ($red)  = grep { $_->{color} eq 'Red'  } @xmlawards;
	my ($blk)  = grep { $_->{color} eq 'Blk'  } @xmlawards;

	my $rb_total = sprintf("%.2f", $red->{award} + $blk->{award});

	my $suffix = $txt_award_suffix ? $txt_award_suffix : '';

	my $line1 = $line;
	$line1 =~ s/\d+\.\d+/$gold->{award}/;
	$line1 .= $suffix;

	my $line2 = $line;
	$line2 =~ s/\d+\.\d+/$rb_total/;
	$line2 .= $suffix;

	return ($line1, $line2);
}

sub insert_placement {
	my ($line, $pair_ref) = @_;

	# find the dot positions in a line like this:
#No Name   Name   |Flt|Rnk-A|Rnk-B|Rnk-C|Rnk-A|Rnk-B|Rnk-C| Score | Pct  |Awards   |
#1 xx yy  ww zz     C   .     .     .   |   .     .     .     94.42  49.96 
#       $dotElement     0     1     2       3     4     5       6      7
#
#      						or, a line with Quals but no Overall rankings
#
#---------------------| Qualifiers |           Section       |      |Section  |
#No Name    Name  |Flt| A   B   C  |Rnk-A|Rnk-B|Rnk-C| Score | Pct  |Awards   |
#1 xx yy  ww zz     C   Q   Q   Q     .     .     .     94.42  49.96          
#       $dotElement                   0     1     2       3     4     
#
#      						or, a line with Qualifiers + Overall rankings
#
#------------------|   | Qualifiers |      Overall    |           Section       |      |Final    |
#No Name     Name  |Flt| A   B   C  |Rnk-A|Rnk-B|Rnk-C|Rnk-A|Rnk-B|Rnk-C| Score | Pct  |Awards   |
#1 xx yy  ww zz      C           Q    .     .     .   |   .     .     .     94.42  49.96 
#       $dotElement                   0     1     2       3     4     5       6      7

	my (@dotpos, $dotElement); 
	while ($line =~ /\./g) {
		push @dotpos, pos($line) - 1;
	}
	my $place 		 = $pair_ref->{place}; 
	if ($has_overalls) {
		$dotElement = $pair_ref->{stratnum} + ($pair_ref->{atype} eq 'Overall' ? 0
																						 :$pair_ref->{atype} eq 'Section' ? 3 : 0);
	} else {
		$dotElement = $pair_ref->{stratnum}; 
	}

	my $target = $dotpos[$dotElement - 1];
	substr($line, $target, 1, $place);

	return $line;
}

#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Std;
use XML::Simple;
use File::Basename;

our %opts;
getopts('d:', \%opts);  # call getopts BEFORE using @ARGV
our $DIAG = $opts{d} // 1; # default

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

	warn << 'DONE';

Usage: $bname [options] <file(s) or wildcard>

	-	Read ACBL xml file(s) describing a club game(s) 
	-	Identify the authoritative ACBL awards.  
	-	For each event and each section of that club game, 
		-	open the associated already-existing .TXT file produced by 
				rg.pl, or equivalently, ACBLscore report command
				"Reports (menu) -> Recap/Press (menu) -> Screen/File (LR) -> 8."
		-	Replace the (incorrect) awards in the .TXT file with the 
			correct award(s) from the XML file.  
		-	Write the corrected .TXT file to a subfolder named ".\Corrected"  
	-	Subfolder .\Corrected is created if it does not already exist.

Options:
  -d <num>	Debug level 0:2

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

# ------------------------------------------------------------
# Main loop over XML files
# ------------------------------------------------------------
FILE: foreach my $xmlfile (@xmlfiles) {

	# 1. Identify basename + section (long or short filename)
	my ($dirpath, $basename, $session) = parse_xml_filename($xmlfile);

	# 2. Load XML
	my $xml = XML::Simple->new(ForceArray => 1)->XMLin($xmlfile);

	# Loop over XML events
	foreach my $event (@{ $xml->{EVENT} }) {

		my $event_type				= $event->{EVENT_TYPE};
		my $event_description = $event->{EVENT_DESCRIPTION}[0];
		# diag(1, "EVENT_DESCRIPTION=[$event_description]");

		# Loop over sessions (usually one, but XML allows multiple)
		foreach my $session_block (@{ $event->{SESSION} }) {

			# Loop over sections
			foreach my $section (@{ $session_block->{SECTION} }) {

				my $section_id = $section->{SECTION_ID};

				# Build TXT filename PER SECTION
				my $txtfile 	= "${dirpath}${basename}${session}${section_id}.TXT";
				my @txt_lines = read_txt_file($txtfile);

				print STDERR 
					"\n\t=== Processing XML file: $xmlfile TXT file: $txtfile ===\n";

				# Build corrected output filename PER SECTION
				my $corrected_dir = "$dirpath/Corrected";
				mkdir $corrected_dir unless -d $corrected_dir;
				my $corrected_file = 
					"$corrected_dir/${basename}${session}${section_id}.TXT";

				if ($event_type eq 'PAIRS') {
					my @pairs = extract_pairs_for_section($section);
					my @updated = 
						update_pair_awards(\@txt_lines, \@pairs, $event_description);
					write_txt($corrected_file, \@updated);
				}
				elsif ($event_type eq 'TEAMS') {
					my @teams = extract_teams_for_section($event);
					my @updated = 
						update_team_awards(\@txt_lines, \@teams);
					write_txt($corrected_file, \@updated);
				}
				else {
					diag(0, "Skippng EVENT_TYPE '$event_type'.");
				}
			} # section loop
		} # session loop
	} # event loop
} # xmlfile loop
exit;

# -------------------------
# Subroutines
# -------------------------

sub diag {
	my ($level, $msg) = @_;
	return if $level > $DIAG;
	print "$msg\n";
}

sub read_txt_file {
	my ($txt_filename) = @_;

	open my $fh, '<', $txt_filename
	or die "Cannot open TXT file '$txt_filename': $!";

	my @lines = <$fh>;
	close $fh;

	return @lines;
}

sub find_award_column {
	my (@lines) = @_;

	foreach my $line (@lines) {
		if ($line =~ /Awards/) {
			my $award_col = index($line, 'Awards');
			return $award_col;
		}
	}

	die "Could not find Award column in TXT file";
}

sub is_pair_continuation_line {
  my ($line, $award_col) = @_;

	# Blank line or too short → cannot be continuation
	return 0 if !defined($line) || $line =~ /^\s*$/;
	return 0 if length($line) <= $award_col;

	# Identify the award field safely
	my $field = substr($line, $award_col, 20);

  # Must contain an award
  return 0 unless $field =~ /\d+\.\d+/;

  # Everything BEFORE the award column must be blank
  my $prefix = substr($line, 0, $award_col);
  return $prefix =~ /^\s*$/;
}

sub update_pair_awards {
	my ($lines_ref, $xml_pairs_ref, $event_description) = @_;

	my @lines = @$lines_ref;
	my @xml_pairs = @$xml_pairs_ref;

	#######################################################################		
	# 1) Identify movement type so we can assemble the full pair_id
	#######################################################################		
	my $movement = $xml_pairs_ref->[0]{direction} ? 'MITCHELL' : 'ONEWINNER';
	my $dir = ''; # assume ONEWINNER

	my $award_col = find_award_column(@lines);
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
		# Pair line: leading number preceded by 0 or 1 space ONLY
		#######################################################################		
		next LINE unless $line =~ /^\s{0,1}(\d+)\s+/;

		my $pair_num = $1;
		$txt_pair = $pair_num.$dir ;
		$pair_cntr++;
		
		#######################################################################		
		# 3) Identify TXT award field
		#######################################################################		
		my $award_field = substr($line, $award_col, 20);

		#######################################################################		
		# 3a) Identify TXT award amt, TXT award color+reason (if exists)
		#######################################################################		
		my ($txt_award, $txt_award_suffix);

		if ($award_field =~ /(\d+\.\d+)(.*)$/) {
			($txt_award, $txt_award_suffix) = ($1, $2);
		}
		elsif ($award_field =~ /(\d+\.\d+)/) {
			($txt_award, $txt_award_suffix) = ($1, undef);
		}
		else {
			($txt_award, $txt_award_suffix) = (undef, undef);
		}

		#######################################################################		
		# 3b) Find matching XML pair and retrieve XML award(s), if any. 
		# Then sort by color priority.  (NAP, IMG)
		#######################################################################		

		my ($xml_pair);
		if ($movement eq 'ONEWINNER') {
			($xml_pair) = grep { $_->{pair_num} == $pair_num } @xml_pairs;
		} else {
		 Mitchell: # match both pair number AND direction
				($xml_pair) = grep {
				$_->{pair_num} == $pair_num &&
				$_->{direction} eq $dir
			} @xml_pairs;
		}

		# !!!! warn if $xml_pair not found;
		if (!$xml_pair) { 
			diag (0, "Failed to find $txt_pair in XML file $xmlfile !");
			next FILE;
		}
		
		my @xmlawards = @{ $xml_pair->{awards} || [] };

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
		# 4) Analyze 4 award cases: 
		# 		XML empty, TXT file has award(s); (outdated TXT)
		# 		XML empty, TXT empty
		# 		XML has award, TXT empty; (outdated TXT)
		# 		XML has award, TXT file has award(s) - normal situation
		# 		
		#######################################################################		

		# Case 1: XML empty, TXT has award; (outdated TXT)
		if (@sorted == 0 && defined $txt_award) {

			# remove TXT award, replace with 10 spaces
			substr($lines[$line_idx], $award_col, 10) = ' ' x 10;

			diag (0, 
				"Removing award $txt_award for pair $txt_pair: (Outdated TXT file)");
			
			# check for line continuation.  If continuation line
			# found, remove it. 
			my $cont_idx = $line_idx + 1;

			if (is_pair_continuation_line($lines[$cont_idx], $award_col)) {
				splice(@lines, $cont_idx, 1);
			
				diag (0, "Removing continuation line.");
			}

			next LINE;
		}

		# Case 2: XML empty, TXT empty.  No update req'd.
		next LINE if !$txt_award && @xmlawards == 0;

		# Case 3: XML has award, TXT missing (outdated TXT) - 
		# issue msg, continue to normal update
		if (@sorted > 0 && !$txt_award) {
			diag (0, 
				"Adding award $sorted[0]->{award}$sorted[0]->{color} for pair $txt_pair: (Outdated TXT file)");
			if ($sorted[1]->{award} > 1) {
			diag (0, 
				"Adding second award $sorted[1]->{award}$sorted[1]->{color}");
			}
		}

		# Case 4: XML has award, TXT has award - 
		# continue to normal update


		#######################################################################		
		#  Prepare for normal award update
		#  	Identify TXT color (if exists)
		#######################################################################		
		my ($txt_color) = $award_field =~ /(Blk|Red|Silver|Gold)/i;

		my $msgAward = $award_field;
		chomp $msgAward;
		$msgAward =~ s/^\s+// ;
		my $matchmsg = $msgAward 
			?  ($txt_color 
					?  "$msgAward $txt_color" 
					:  "$msgAward") 
			: "(no award)";

		diag (2, "TXT: Found pair $txt_pair: $matchmsg");


		#######################################################################
		# >>> 5a) EARLY AD HOC CHECK (must run BEFORE normal logic) <<<
		#						or
		# >>> 5b) EARLY +GOLD+ CHECK (must run BEFORE normal logic) <<<
		#######################################################################

		if ( ($event_description =~ /ad hoc/i) or
			 ($event_description =~ /\+GOLD\+/i )
			&&
			@xmlawards > 1 &&
			!$txt_color) {

			my $split_msg = "split award game $event_description detected for pair $pair_num$dir";
				 $split_msg.= "\n orig award=$txt_award";
			diag(0, $split_msg);

			my $first  = $sorted[0];   # highest color
			my $second = $sorted[1];   # lowest color (Blk)

			### Replace TXT amt with first XML amt ###

			# Update award field: 
			# 	i) Replace numeric part
			$award_field =~ s/(\d+\.\d+)/$first->{award}/;

			# 	ii) Append color & TXT 'reason', if existing
			$award_field =~ s/\s+$//;
			$award_field .= $first->{color}.$txt_award_suffix;

			substr($lines[$line_idx], $award_col, 20) = $award_field;
			$lines[$line_idx] =~ s/\n?$//;   # strip any existing newline
			$lines[$line_idx] .= "\n";	   	 # ensure newline

			# 	iii) Insert continuation line
			my $first_decimal = index($award_field, '.');
			my $indent = $award_col + $first_decimal -1;

			my $cont_line = (' ' x $indent)
										. $second->{award}
										. $second->{color}
										. $txt_award_suffix
										. "\n";

			splice @lines, $line_idx+1, 0, $cont_line;

			# diag(1, "Ad Hoc/+GOLD+ split: pair $pair_num$dir");
			diag(0, "	first:  $first->{award} $first->{color}");
			diag(0, "	second: $second->{award} $second->{color}");

			next LINE;   # IMPORTANT: skip ALL normal logic
		} # Ad Hoc / +GOLD+

		#######################################################################		
		###     NORMAL PAIRS LOGIC (award not split-by-ACBL)
		### 6) Carefully ensure XML award(s) for this pair are correct.
		#
		# Check whether award color should be included.
		#   if ($txt_color = $xml_color) replace award amt, ignore color
		# 	if (!$txt_color && 
		# 		($xml_color eq 'Blk') or 
		# 		($xml_color eq 'Silver')   Same: replace award amt, ignore color
		#######################################################################		

		my $xml_award = $sorted[0]->{award};
		my $xml_color = $sorted[0]->{color};
		
		my $ok_to_update =
	  (!defined $txt_color && ($xml_color eq 'Blk' || $xml_color eq 'Silver')) || 
			( defined $txt_color && $txt_color eq $xml_color);
		
		if (not $ok_to_update) {
			my $mismatch_msg =
				"Cannot update mismatched TXT award $txt_award$txt_award_suffix " .
				"with XML award '$xml_award$xml_color' due to color mismatch.";
			warn $mismatch_msg;
		}

		### if !$txt_color Replace numeric part only 
		$award_field =~ s/(\d+\.\d+)/$xml_award/;
		substr($lines[$line_idx], $award_col, 20) = $award_field;

		my $update_msg;
		if (!$txt_color) { # no TXT color; XML color eq Blk or Silver
			$update_msg =
			"Updated: pair $pair_num$dir old=$txt_award$txt_award_suffix new=$xml_award$txt_award_suffix";
		} else { # $txt_color was 'Blk' or 'Red' (NAP) & $xml_color matched
			$update_msg =
			"Updated: pair $pair_num$dir old=$txt_award$txt_award_suffix new=$xml_award$xml_color";
		}
		diag(1, $update_msg);



		### Continuation line handling - NAP, IMG only
		my $cont_idx = $line_idx + 1;

		while ($cont_idx <= $#lines && 
			is_pair_continuation_line($lines[$cont_idx], $award_col)) {

			my $afield = substr($lines[$cont_idx], $award_col, 20);
			my ($c_txt_award) = $afield =~ /(\d+\.\d+)/;
			my ($c_txt_color) = $afield =~ /(Blk|Red|Silver|Gold)/i;

			# assure xml_color eq txt_color (which must exist on continuation line)
			my ($c_xml_award_hash) =
				grep { $_->{color} eq $c_txt_color } @xmlawards;

			if ($c_xml_award_hash) {
				my $c_xml_award = $c_xml_award_hash->{award};
				my $c_xml_color = $c_xml_award_hash->{color};
				$afield =~ s/(\d+\.\d+)/$c_xml_award/;
				substr($lines[$cont_idx], $award_col, 20) = $afield;
				diag(1, "		  contin  old=$c_txt_award$c_txt_color  new=$c_xml_award$c_xml_color");
			}

			$cont_idx++;
		} # is_pair_continuation
	} # lines loop

	# Finished TXT file looping
	# Final stall check: TXT ended before discovering all @xml_pairs!!
	if ($pair_cntr < @xml_pairs) {
		warn "TXT traversal ended early: matched only $pair_cntr of scalar(@xml_pairs) pairs\n";
		warn "Last TXT pair processed: $txt_pair\n";
		warn "Last XML pair processed: $xml_pairs[-1]{pair_num}$xml_pairs[-1]{direction}\n";
		
		die "STALL: TXT traversal ended early. Expected "
			. scalar(@xml_pairs) . " pairs, but only matched $pair_cntr.\n";
	}

	return @lines;
}

sub parse_xml_filename {
	my ($xmlfile) = @_;

		# We mainly need $dirpath.  We'll derive correct $basename next.
	my ($basename, $dirpath, $ext) = fileparse($xmlfile, qr/\.xml$/);

		# Derive correct basename from two possible xml filename formats:
		# 1) 1705698508-cjmEQoXCoj@240119.ACM.xml
		# 2) 260714A.xml
		my ($trunc,$session);
		if ($basename =~ /\@(\d{6})\.AC([A-Z])/i) {
			$trunc 		= $1;
			$session  = uc($2);
		}
		elsif ($basename =~ /^(\d{6})([A-Z])\.xml$/i) {
			$trunc 		= $1;
			$session  = uc($2);
		} else {
			warn "XML file $xmlfile not formatted correctly\n";
		}

	return ($dirpath, $trunc, $session);
}

sub write_txt {
	my ($txt_filename, $lines_ref) = @_;

	# my $outdir = 'Corrected';

	# Create folder if missing
	# if (! -d $outdir) {
	# 	mkdir $outdir or die "Cannot create directory '$outdir': $!";
	# }

	open my $fh, '>', $txt_filename
		or die "Cannot write to '$txt_filename;': $!";

	foreach my $line (@$lines_ref) {
		print $fh $line;
	}

	close $fh;

	diag(1, "Wrote corrected TXT: $txt_filename;");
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
			direction => substr($pair->{DIRECTION}[0] // '', 0, 1),
			awards	=> \@awards,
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

	# Main award
	my $field = substr($lines->[$line_idx], $award_col, 8);
	$field =~ s/(\d+\.\d+)/$awards[0]{award}/;
	substr($lines->[$line_idx], $award_col, 8) = $field;

	# Continuation award (second color)
	if ($awards[1]) {
		my $cont_idx = $line_idx + 1;

		if ($cont_idx <= $#$lines && 
			is_team_continuation_line($lines->[$cont_idx], $award_col)) {

			my $cf = substr($lines->[$cont_idx], $award_col, 8);
			$cf =~ s/(\d+\.\d+)/$awards[1]{award}/;
			substr($lines->[$cont_idx], $award_col, 8) = $cf;
		}
	}
}

sub update_team_awards {
	my ($lines_ref, $teams_ref) = @_;

	my @lines = @$lines_ref;
	my @teams = @$teams_ref;

	my ($left_col, $right_col) = find_team_award_columns(@lines);

	for my $line_idx (0 .. $#lines) {

		my $line = $lines[$line_idx];

		next unless $line =~ /^\s{0,2}(\d+)\s+/;
		my $team_id = $1;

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

	# if ($is_img) {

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
	# }
}
	

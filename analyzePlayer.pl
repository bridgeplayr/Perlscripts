#!/usr/bin/perl -w
#
# From the player name or player num passed in, or entered via query,
# print csv-formatted results for that player from the existing
# ACBLscor files along with their corresponding BWS file.
#
# Fill in these fields for each session played:
# Game_Date	Player	Partner	MyScore	PardsScore	DefScore	TotScore	Finish	MPAward	
# #GoodOff GoodOff	#GoodDef GoodDef %Offense %Defense	
# #Tops	%Tops	#Botts	%Botts
# 
# Examine the results & BWS files from these dirs:
# C:\Users\Rick\Documents\albanycorvallisbridgeclub.org\game_scores\results\2010..2017\01..12
# C:\Users\Rick\Documents\albanycorvallisbridgeclub.org\game_scores\Albany_results\2018..2020\01..12
# C:\Users\Rick\Documents\albanycorvallisbridgeclub.org\game_scores\Corvallis_results\2018..2020\01..12
# 
# Glob for the BWS files first, then, if the corresponding .ACA, .ACE or .ACM file exists, look for the player in the
# results and print the record of his/her performance.
#
# Use it lak dis:
#
# analyzePlayer.pl [Richard Garvin | P889224 | 7889224] [-v] -s session >garvin.csv 2>garvin.err.txt
#
# where -v option is 'verbose'
# where -s session is a game reference like 200214M.  I'll have to guess
# whether it's for Albany or Corvallis.
#

use strict;
use FindBin;
use lib $FindBin::Bin;

use Config;
use JSON::PP;
use ACBLgamedecode;
use Term::ReadLine;

my $VERSTR = '1.0.7';

# Exit codes
my $EXIT_SUCCESS          =   0;
my $EXIT_ARG_PARSING      =  -1;
my $EXIT_FILE_ERR         =  -2;
my $EXIT_BWS_ERR          =  -3;
my $EXIT_NEED_32_BIT_PERL =  -4;

my ($entrysearch, $Playern, $playern, $fname, $lname, @matches,
				$verbose, $session, $month, $year ) ;

# my @out = ('Game_Date', 'Player', 'Partner', 
# 	'MyScore', 'PardsScore',	'DefScore',	'TotScore',	'Finish',	
# 	'GoodOff', 'GoodDef',	
# 	'%Offense',	'MPAward',	'%Defense',	
# 	'#GoodOff',	'#GoodDef',	
# 	'#Tops',	'%Tops',	'#Botts',	'%Botts');

if (scalar(@ARGV) == 0) { # failed to provide player no or name
  (my $bname = $0) =~ s/.*[\\\/]//;

  print <<"DONE";
  
  Missing parameter

  Usage: $bname <7889224 | Richard Garvin> [-s(ession) YYMMDD{MAE}] [-m month ##] [-y year ####] (-v) 
	
	This progam produces a csv formatted summary for the player designated, and
	her partner, for a single session; for example, this command $bname 7889224 -s 200214M 
	produces this output (with header line):

Game Date,Rating,Club,Player#,Pard,BdsPlayed,Top,YouDeclr,DeclScr%,PardDeclr,PardScr%,Defend,DefScr%,TotScr%,Finish,Award,#GoodDeclr,#GoodDef,%Declaring,#Tops,%Tops,#Botts,%Botts
02/14/2020,Club Masterpoint,Corvallis Duplicate Bridg,7889224,CRethlefsen,26, 6, 7, 73.81, 4, 68.75,15, 57.22, 63.46,1..,1.50,8\11,7\15, 42.31,11, 42.31, 3, 11.54

	along with a trailer line explaining some fields.

	If no single session game was entered, this program builds a CSV file of a player's performance 
  from ALL games since (2010).

	This program operates in other modes - for analysis of an entire month, enter -m followed by the number of
	the month Jan=1, Dec=12.  The current year is assumed unless you enter a number following the -y argument.

	For analysis of an entire year, enter -y followed by the 4-digit year (without a -s or -m option.)

  A player's name or player number is expected to be passed in as a parameter since Perl is so lousy at 
  keyboard data entry, but if you didn't do so, enter your player name or number now.

DONE
	my $term =Term::ReadLine->new();
	$entrysearch = $term->readline ('Player name (First Last) or player # > ');
	chomp $entrysearch ;

	exit if length $entrysearch == 0; # give up if nothing entered

} else {
	while (my $arg = shift (@ARGV) ) {
		if ( substr($arg,0,1) ne '-' ) { # fails if someone's name contains a "-" !!
			$entrysearch .= " ";
			$entrysearch .= ucfirst $arg ;
		} elsif (substr($arg,1) eq 'v') {
			$verbose++;
			print STDERR "Verbose mode enabled\n" ;
		} elsif (substr($arg,1) eq 'm') {
			$month = shift (@ARGV) ;
			$month = sprintf ("%02d", $month) ; # add leading zero
		} elsif (substr($arg,1) eq 'y') {
			$year = shift (@ARGV) ;
			if (length $year == 2) { # year must be 4 digits
				$year =  $year + 2000
			}
		} elsif (substr($arg,1) eq 's') {
			$session = shift (@ARGV) ;
		} else {
			print STDERR "\n unknown option $arg (ignored).\n";
			next;
		}
	}
}

$entrysearch =~ s/^\s+//; # trim leading spaces
$entrysearch =~ s/\s+$//; # trim trailing spaces

# print "searching for string $entrysearch\n";

#-----------------------------------------------------------------------------
# find the player num from the search string
my @searchresults = PlayerSearch($entrysearch) ;
if ($searchresults[0] ne "") {
	$Playern = $searchresults[0] ; 
	$playern = $searchresults[1] ;
}

my $oldresdir = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\results" ;
my $Albresdir = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\Albany_results" ;
my $Crvresdir = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\Corvallis_results" ;
my $NDlresdir = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\NewDeal_results" ;
my (@resfiles, @Albfiles, @Crvfiles, @NDlfiles) ;

if (defined $session) { # first priority - analyzing just one game
	my $yy = substr($session,0,2);
	my $mm = substr($session,2,2);
	my $dd = substr($session,4,2);
	my $MAE= substr($session,6,1);
	@resfiles = glob ("$oldresdir\\20$yy\\$mm\\$session.BWS");
	@Albfiles = glob ("$Albresdir\\20$yy\\$mm\\$session.BWS");
	@Crvfiles = glob ("$Crvresdir\\20$yy\\$mm\\$session.BWS");
	@NDlfiles = glob ("$NDlresdir\\20$yy\\$mm\\$session.BWS");
	print STDERR "Analyzing single session $session" ;
} elsif (defined $month) { # analyzing one month, some year
	if (not defined $year) {
		(undef, undef, undef, undef, undef, $year, undef, undef, undef) = localtime ;
		$year = $year + 1900;
	}
	@resfiles = glob ("$oldresdir\\$year\\$month\\??????[MAE].BWS");
	@Albfiles = glob ("$Albresdir\\$year\\$month\\??????[MAE].BWS");
	@Crvfiles = glob ("$Crvresdir\\$year\\$month\\??????[MAE].BWS");
	@NDlfiles = glob ("$NDlresdir\\$year\\$month\\??????[MAE].BWS");
	print STDERR "Analyzing month $month, year $year" ;
} elsif (not defined $month and defined $year) {# analyzing one specific year
	@resfiles = glob ("$oldresdir\\$year\\??\\??????[MAE].BWS");
	@Albfiles = glob ("$Albresdir\\$year\\??\\??????[MAE].BWS");
	@Crvfiles = glob ("$Crvresdir\\$year\\??\\??????[MAE].BWS");
	@NDlfiles = glob ("$NDlresdir\\$year\\??\\??????[MAE].BWS");
	print STDERR "Analyzing year $year" ;
} else { # searching back to 2010
	@resfiles = glob ("$oldresdir\\20??\\??\\??????[MAE].BWS");
	@Albfiles = glob ("$Albresdir\\20??\\??\\??????[MAE].BWS");
	@Crvfiles = glob ("$Crvresdir\\20??\\??\\??????[MAE].BWS");
	@NDlfiles = glob ("$NDlresdir\\20??\\??\\??????[MAE].BWS");
	print STDERR "Analyzing all years" ;
}
print STDERR " for player $playern.\n";

# print "Found ", @resfiles+0, " old results files\n";
# print "Found ", @Albfiles+0, " Alb results files\n";
# print "Found ", @Crvfiles+0, " Crv results files\n";
# print "Found ", @NDlfiles+0, " NDl results files\n";

my $MAEL;
my ($err, $gm );
my $bwsfile ;

#------------ Main Loop ------------------------------------------------------
print "Game Date,Rating,Club,Player#,Pard,BdsPlayed,Top,YouDeclr,DeclScr%,PardDeclr,PardScr%,Defend,DefScr%,TotScr%,Finish,Award,#GoodDeclr,";
print "#GoodDef,%Declaring,#Tops,%Tops,#Botts,%Botts\n" ;

FILELOOP:
foreach $bwsfile (@NDlfiles, @Albfiles, @Crvfiles, @resfiles ) {
	next if (! -e $bwsfile) ;
# print "bwsfile = $bwsfile\n";
#foreach $bwsfile ("C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\results\\2016\\05\\160522A.BWS" ) {
	# print "Looking for $Playern in $bwsfile\n";
	#$bwsfile = "C:\\ACBLSCOR\\GAMEFILE\\200107A.BWS" ;
	#$bwsfile =
	#"C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\results\\2014\\11\\141121E.BWS" ;
	#"C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\Corvallis_results\\2018\\04\\180410A.BWS" ;
	#"E:\\ACBLscore\\GAMEFILE\\Archive\\180410A.BWS" ;
	$MAEL = substr ($bwsfile, -5, 1) ;
	(my $scrfname = $bwsfile ) =~ s/$MAEL\.BWS/\.AC$MAEL/;

  (my $bwsfilen = $bwsfile)  =~ s/.*[\\\/]//;
  (my $scrfilen = $scrfname) =~ s/.*[\\\/]//;

	if (! -e $scrfname) {
		print STDERR "$scrfilen not found\n"; 
		next ;
	} else {
		($err, my $bws) = ACBLgamedecode::readBWSfiles($bwsfile);
  	if ($err) {
    	print STDERR "Failed to parse BWS file(s).\n$err\n";
			next;
    	# exit($EXIT_BWS_ERR);
  	}
		print STDERR "Opening $bwsfilen + $scrfilen\n" ;
		($err, $gm) = ACBLgamedecode::decode($scrfname, undef, $bws);
		if ($err == -257) {
    	print STDERR "Not an ACBLscore game file: $scrfname (skipped)\n";
			next ;
    	# exit;
  	}
	} 
#-----------------------------------------------------------------------------

	# don't bother with "No Masterpoints" games
	if ( $gm->{'event'}[0]{'rating_id'} == 0 ) {
		print STDERR "skipping No Masterpoints game $scrfilen\n";
		next ;
	}

	# don't count tournaments - and where did you get those anyway?  Had to add 'rating_id' qualifier 
	# because of some games in 6/19 where tourn_flag was set, although not a tournament
	if ( $gm->{'event'}[0]{'tournament_flag'} == 1 and
			   $gm->{'event'}[0]{'rating_id'} == 5 ) {
		print STDERR "skipping tournament game $scrfilen\n";
		next ;
	}

	# don't mess around with Individual games - no pard!
	if ( $gm->{'event'}[0]{'event_type'} =~ /Individual/ ) {
		print STDERR "skipping Individual game $scrfilen\n";
		next ;
	}
	print STDERR "Parsing $bwsfilen + $scrfilen for $playern/$Playern\n\n" if $verbose ;

	# print STDERR "This game has ",scalar @{ $gm->{'event'} }, " events\n" if scalar @{$gm->{'event'} } > 1 ;
	my @ResultsSearch = FindPlayerEntry($Playern, $playern) ;

	my $event =          $ResultsSearch[0] ;
	my $section =        $ResultsSearch[1] ;
	my $pair_id =        $ResultsSearch[2] ;
	my $PlayerPosition = $ResultsSearch[3] ;
	my $boards_played =  $ResultsSearch[4] ;
	my $award =          $ResultsSearch[5] ;
	my $flt   =          $ResultsSearch[6] ;
	my $bdtop =          $ResultsSearch[7] ;
	my $movement_type =  $ResultsSearch[8] ;
	my $Pard =      		 $ResultsSearch[9] ;

	next if $bdtop == 0 ;
	next if $ResultsSearch[1] eq "" ; # examine next game if playern didn't play in this game
	# exit if $ResultsSearch[1] eq "" ;

	#--- Found player in this score file/BWS file combo - gather play info -------
	# Find her section and pair_id, and other summary data
	my %pairhash      = %{ $gm->{'event'}[$event]{'section'}{$section}{'entry'} };
	my $eligible      = $pairhash{$pair_id}{'eligibility'}; # limited eligibility if > 0
	my $score_unscaled= $pairhash{$pair_id}{'score_unscaled'};
	my $score_final   = $pairhash{$pair_id}{'score_final'};
	my $nstrats       = $gm->{'event'}[$event]{'nstrats'};
	my $Overall_flag  = $gm->{'event'}[$event]{'section'}{$section}{'has_overall_rankings'};
	my $NBoards       = $gm->{'event'}[$event]{'section'}{$section}{'nboards'}; # ACBLscore assumes this number of boards played
	my $BoardsPerRound= $gm->{'event'}[$event]{'section'}{$section}{'boards_per_round'};
	my $rounds        = $gm->{'event'}[$event]{'section'}{$section}{'rounds'};

	# sometimes games end before the expected number of rounds is played.  NBoards is the "expected" number of boards to be
	# played, but the # round x # boards per round is the "actual" number of boards played
	my $BoardsToBePlayed = $NBoards > $rounds * $BoardsPerRound ? $rounds * $BoardsPerRound : $NBoards ;

#	if ($verbose) {
#		print "player $playern played up to $BoardsToBePlayed boards in event $event in section $section in this $movement_type movement";
#		print " as pair $pair_id, at position ", $PlayerPosition," and earned $award mps.\n\n";
#		print "Final mtchpt score = $score_final; unscaled mtchpt score = $score_unscaled\n";
#	}

# accumulate results for this player and his partner
# if pair_id has an 'N' or 'E' appended, then this is a Mitchell movement, so you need to search only NS or only EW pairs 
# for each board - as opposed to a Howell movement (no 'N' or 'E' appended), where you MUST search BOTH the NS pair num 
# as well as the EW pair num to see if they played this board.  Ugh.
	my $nevents = scalar @{$gm->{'event'} } ;
	my @allsections ; # 2-dim array of sections in each event

	foreach my $e ( 0.. $nevents-1 ) {
		foreach my $s ( keys %{ $gm->{'event'}[$event]{'section'} } ) { 
			push @{$allsections[$e]}, $s ;
		}
	}

	my $club               = defined $gm->{'event'}[$event]{'club'} ? $gm->{'event'}[$event]{'club'} : ""; # lazy director
	my $date               = $gm->{'event'}[$event]{'date'} ;
	my $rating             = $gm->{'event'}[$event]{'rating'} ;
	my @sections           = (sort alpha keys %{ $gm->{'event'}[$event]{'section'} }) ; # list of all sections in this event
	my $cararef      		  = $gm->{'event'}[$event]{'combining_and_ranking'} ;
	my $combined_sectsaref = $cararef->[0]->[0] ; # ref to inner-most array, which is the list of combined sections
	my $ranking_together   = scalar @$combined_sectsaref > 1 ; # flag that > 1 section are ranked together
	
	my $MyPairn = 0 ;
	my $MyDir   ="" ;
	($MyPairn, $MyDir) = $pair_id =~ /(\d+)([NE]*)/;
	
	print STDERR "$playern played with $Pard in section $section playing as pair $MyPairn$MyDir\n" if $verbose;
	
	my %bdhash = %{ $gm->{'event'}[$event]{'section'}{$section}{'board'} };
	
	my $DeclTotmp=0; my $PardTotmp=0; my $DefTotmp=0; my $Totmp=0; my $PlayedBds=0;
	my $DefCnt =0 ; my $OffCnt=0; my $DeclCnt=0; my $PardCnt=0; my $TopCnt=0; my $BotCnt=0 ; my $PassoutCnt=0;
	my $GoodOffCnt = 0; my $GoodDefCnt = 0; my ($OffensePct, $DefensePct) ;
	
# print "boards in this section: ", join ',',(sort numerically keys %bdhash),"\n";

	next unless scalar @{$bdhash{"1"}[0]} > 8 ; # bail when BWS file provides no contract info

	foreach my $bd (sort numerically keys %bdhash ) {
		my ($NSpr, @NSmp, $EWpr, @EWmp, $dclr, @Compmp, @Mymp) ; # NSmp, EWmp are 2-dim arrays of the set of mps for each bd
                                                         		# Compmp is a 2-dim array of scores in MY dir. Declmp are 
																												 		# mtchpts earned when playern is declaring.
		my ($ContractLevel) ; # occasional string 'Pass' or 'Not Played'
		my $MyDirThisBd ; # for Howell movements, players change direction from board to board.  Save that info for each bd so that
							      	# when it comes time to calculate the top score we know which set of matchpoints to use.
		if (defined $bdhash{$bd}[0]) {
			next unless scalar @{$bdhash{$bd}[0]} > 8 ; # bail when BWS file provides no contract info
		}
		foreach my $round (0 .. (scalar @{$bdhash{$bd} } -1) ) {
			$NSpr              = ${$bdhash{$bd}[$round]}[2]  ; #pair sitting NS
			$NSmp[$bd][$round] = ${$bdhash{$bd}[$round]}[4]  ;
			$EWpr              = ${$bdhash{$bd}[$round]}[5]  ; #pair sitting NS
			$EWmp[$bd][$round] = ${$bdhash{$bd}[$round]}[7]  ;
			$ContractLevel     = ${$bdhash{$bd}[$round]}[8]  ; # "PASS" ?
			$dclr              = ${$bdhash{$bd}[$round]}[10] ; #direction of declarer
	
			# break out of the loop when a Howell MyPairn matches either NS or EW pair; otherwise (MItchell), break out only 
			# when MyPairn matches MyDir
			if ($MyDir eq "") { # Howell movement
				next unless ($MyPairn == $NSpr) or ($MyPairn == $EWpr) ;
			} elsif ($MyDir eq "N") {
				next unless ($MyPairn == $NSpr) ;
			} else {
				next unless ($MyPairn == $EWpr) ;
			}
			next if ${$bdhash{$bd}[$round]}[3] =~ /not played/i ;
			$PlayedBds++;
			# special case of a passed out hand
			if ( $ContractLevel =~ /pass/i ) { 
				$PassoutCnt++;
				if ($MyPairn == $NSpr) {
					$MyDirThisBd = 'NS';
					$Mymp[$bd] = $NSmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
				} elsif ($MyPairn == $EWpr) {
					$MyDirThisBd = 'EW';
					$Mymp[$bd] = $EWmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
				}
				# print "$playern passed bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				next ; # makes no sense to gather offense or defense info for a passed-out board
			}

			if ($MyDir eq "") { # Howell movement - must search both NS & EW pair no's
				if ($MyPairn == $NSpr and ($dclr eq 'E' or $dclr eq 'W') ) { 
					$MyDirThisBd = 'NS';
					$Mymp[$bd] = $NSmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$DefTotmp += $Mymp[$bd] ;
					$DefCnt++ ;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodDefCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					# print "They defended bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif ($MyPairn == $EWpr and ($dclr eq 'N' or $dclr eq 'S') ) {
					$MyDirThisBd = 'EW';
					$Mymp[$bd] = $EWmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$DefTotmp += $Mymp[$bd] ;
					$DefCnt++ ;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodDefCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					# print "They defended bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif ( ($MyPairn == $NSpr and ($dclr eq 'N') and ($PlayerPosition == 1))
						or  ($MyPairn == $NSpr and ($dclr eq 'S') and ($PlayerPosition == 2)) ) {
					$MyDirThisBd = 'NS';
					$Mymp[$bd] = $NSmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$DeclTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$DeclCnt++;
					# print "$playern (NS) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif	( ($MyPairn == $EWpr and ($dclr eq 'E') and ($PlayerPosition == 1))
						or  ($MyPairn == $EWpr and ($dclr eq 'W') and ($PlayerPosition == 2)) ) {
					$MyDirThisBd = 'EW';
					$Mymp[$bd] = $EWmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$DeclTotmp += $Mymp[$bd] ;
					$OffCnt++;
					$DeclCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					# print "$playern (EW) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
	  		}
				elsif ( ($MyPairn == $NSpr and ($dclr eq 'N') and ($PlayerPosition == 2))
						or  ($MyPairn == $NSpr and ($dclr eq 'S') and ($PlayerPosition == 1)) ) {
					$MyDirThisBd = 'NS';
					$Mymp[$bd] = $NSmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$PardTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$PardCnt++;
					# print "$Pard (NS) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif	( ($MyPairn == $EWpr and ($dclr eq 'E') and ($PlayerPosition == 2))
						or  ($MyPairn == $EWpr and ($dclr eq 'W') and ($PlayerPosition == 1)) ) {
					$MyDirThisBd = 'EW';
					$Mymp[$bd] = $EWmp[$bd][$round] ; 
					$Totmp += $Mymp[$bd] ;
					$PardTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$PardCnt++;
					# print "$Pard (EW) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
	  		}
			}
			elsif ($MyDir eq "N") { # Mitchell - search only NS pair no's
				$MyDirThisBd = 'NS';
				$Mymp[$bd] = $NSmp[$bd][$round] ; 
				$Totmp += $Mymp[$bd] ;
				if ($dclr eq 'E' or $dclr eq 'W' ) { 
					$DefTotmp += $Mymp[$bd] ;
					$DefCnt++ ;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodDefCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					# print "They defended bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif ( $dclr eq 'N'  and ($PlayerPosition == 1)
						or ($dclr eq 'S') and ($PlayerPosition == 2) ) {
					$DeclTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$DeclCnt++;
					# print "$playern (NS) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif ( $dclr eq 'N'  and ($PlayerPosition == 2)
						or ($dclr eq 'S') and ($PlayerPosition == 1) ) {
					$PardTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$PardCnt++;
					# print "$Pard (NS) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
			}
			elsif ($MyDir eq "E") { # Mitchell - search only EW pair no's
				$MyDirThisBd = 'EW';
				$Mymp[$bd] = $EWmp[$bd][$round] ; 
				$Totmp += $Mymp[$bd] ;
				if ($dclr eq 'N' or $dclr eq 'S' ) {
					$DefTotmp += $Mymp[$bd] ;
					$DefCnt++ ;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodDefCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					# print "They defended bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
				}
				elsif	( $dclr eq 'E'  and ($PlayerPosition == 1)
						or ($dclr eq 'W') and ($PlayerPosition == 2) ) {
					$DeclTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$DeclCnt++;
					# print "$playern (EW) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
	  		}
				elsif	( $dclr eq 'E'  and ($PlayerPosition == 2)
						or ($dclr eq 'W') and ($PlayerPosition == 1) ) {
					$PardTotmp += $Mymp[$bd] ;
					$OffCnt++;
					if ( $Mymp[$bd] > $bdtop/2 ) {
						$GoodOffCnt++ if $Mymp[$bd] > $bdtop/2 ;
					}
					$PardCnt++;
					# print "$Pard (EW) declared bd $bd on round $round & earned $Mymp[$bd] / $bdtop\n" if $verbose ;
	  		}
			}
		} # Finished all rounds for $bd
	
# accumulate all of the scores for this board in the comparison array Compmp, then sort all of those scores and see if
# OUR score on this board is a top or a bottom.  If ranking_together is true, you must add all of the scores in the
# OTHER section(s) to the list of scores for this board.
		if ( defined $MyDirThisBd ) {
			if ($ranking_together) {
				foreach my $s (@$combined_sectsaref) {
					next if $s eq $section ; # get the OTHER section's board's scores; hope it is not in a different $event!
					my %OtherSectionBdHash = %{ $gm->{'event'}[$event]{'section'}{$s}{'board'} };
					# print "keys of OtherSectionBdHash are:",join ',',(keys %OtherSectionBdHash), "\n";
						if (defined $OtherSectionBdHash{$bd}) { # sometimes the 2 sections don't have the same boards!!
							foreach my $round (0 .. (scalar @{$OtherSectionBdHash{$bd} } -1) ) {
								push @{$NSmp[$bd] }, ${$OtherSectionBdHash{$bd}[$round]}[4]  if $MyDirThisBd eq 'NS' ; 
								push @{$EWmp[$bd] }, ${$OtherSectionBdHash{$bd}[$round]}[7]  if $MyDirThisBd eq 'EW' ; 
							}
						}
					}
				}
	
 			# print "awards for this board: ", join ',',(sort @{$NSmp[$bd] } ),"\n";
			@Compmp = reverse sort numerically @{$NSmp[$bd] } if $MyDirThisBd eq 'NS'; # sort mps for THIS bd
			@Compmp = reverse sort numerically @{$EWmp[$bd] } if $MyDirThisBd eq 'EW'; # sort mps for THIS bd
	
			if ( $Mymp[$bd] == $Compmp[0] ) {
				$TopCnt++ ;
				# print "\t and earned or tied the top score\n" if $verbose ;
			}
			if ( $Mymp[$bd] == $Compmp[$#Compmp] ) {
				$BotCnt++ ;
				# print "\t and earned or tied the bottom score\n" if $verbose;
			}
		}
	} # Finished all bds

	# print "Player $playern actually played $PlayedBds bds with $Pard on $date in a $rating game at the $club.\n" if
	# 	$verbose;
	# print "unscaled matchpoint total=$Totmp\n"  if $verbose;
	
	# print "uh oh. bdtop=$bdtop\n" if $bdtop==0 ;
	#my $line ;
	#$line= sprintf "Declarer score= %6.2f%% Pard score= %6.2f%% Def score= %6.2f%% Tot score= %6.2f%% on %6.2f matchpoints\n", 
	#				$DeclCnt>0 ? 100*$DeclTotmp/($bdtop*$DeclCnt) : 0, 
	#				$PardCnt>0 ? 100*$PardTotmp/($bdtop*$PardCnt) : 0, 
	#				$DefCnt >0 ? 100*$DefTotmp/($bdtop*$DefCnt) : 0, 
	#				100*$Totmp/($bdtop*$PlayedBds),
	#				$Totmp*$BoardsToBePlayed/$PlayedBds;
	# print "$line" if $verbose;
	
	#$line= sprintf "Good declarer play= %6.2f%% Good defense play= %6.2f%%\n", 
	#				$OffCnt>0 ? $GoodOffCnt*100/($OffCnt) : 0, 
	#				$DefCnt>0 ? $GoodDefCnt*100/($DefCnt) : 0;
	# print "$line" if $verbose;
	
	#$line= sprintf "Declaring = %6.2f%% Defending = %6.2f%%\n", 
	#				$OffCnt*100/$PlayedBds, $DefCnt*100/$PlayedBds;
	# print "$line" if $verbose;
	
	#$line= sprintf "#Tops $TopCnt (%6.2f%%), # Bottoms $BotCnt (%6.2f%%)\n", 
	#				$TopCnt*100/$PlayedBds, $BotCnt*100/$PlayedBds ;
	# print "$line" if $verbose;
	
	my $finish = GetFinish($event, $section, $pair_id, $eligible, $flt, $nstrats, $Overall_flag); 

	my $slashdate = substr($bwsfile,-9,2) . '/'. substr($bwsfile,-7,2) . '/'. "20" . substr($bwsfile,-11,2) ;
	printf
	"%s,%s,%s,%s,%s,%2d,%2d,%2d,%6.2f,%2d,%6.2f,%2d,%6.2f,%6.2f,%s,%4.2f,%s,%s,%6.2f,%2d,%6.2f,%2d,%6.2f\n",
		$slashdate, $rating, $club, $playern, $Pard, $PlayedBds,$bdtop,  
		$DeclCnt, ($DeclCnt>0 ? 100*$DeclTotmp/($bdtop*$DeclCnt) : "0"), 
		$PardCnt, ($PardCnt>0 ? 100*$PardTotmp/($bdtop*$PardCnt) : "0"), 
		$DefCnt,  ($DefCnt >0 ? 100*$DefTotmp/($bdtop*$DefCnt) : "0"), 
		100*$Totmp/($bdtop*$PlayedBds), $finish, $award, 
		"$GoodOffCnt\\$OffCnt", 
		"$GoodDefCnt\\$DefCnt", 
		$OffCnt*100/$PlayedBds, 
		$TopCnt, $TopCnt*100/$PlayedBds, $BotCnt, $BotCnt*100/$PlayedBds ;
		# ($OffCnt >0 ? $GoodOffCnt*100/($OffCnt) : ""), 
		# ($DefCnt >0 ? $GoodDefCnt*100/($DefCnt) : ""),
		# $DefCnt*100/$PlayedBds, 
}

printf ",,,,,,,%s,%s,%s,%s,%s,%s,,,,%s,%s,%s,%s,,%s,\n",
	"how often you declared","mtchpt % when you were declarer",
	"how often pard declared","mtchpt % when pard was declarer",
	"how often you defended","mtchpt % when defending",
	"Number of times either declarer score > 50%",
	"Number of times defensive score > 50%",
	"How often your side declared","Top or tied","Bottom or tied";
exit;
	
sub numerically { $a <=> $b };
sub alpha { $a cmp $b };

sub PlayerSearch {
	my $string = $_[0] ;
	my ($Plyrn, $plyrn);
	$Plyrn = $plyrn = $string ;
	if ($string =~ /\d+/ ) { # was an ACBL player number.  Replace any leading character with the appropriate #.
		# since J=ascii 74<=>"1", subtract 73 from ordinal value of first char
		if (length $string > 7) {
			print "ACBL player numbers cannot have more than 7 digits.  Try again please.\n"; exit ;
		}
		if (substr ($string, 0, 1)  =~ /[J-R]/ ) { 
		# print "first char is ",uc substr ($string, 0, 1)," and ord value is ",ord uc substr ($string, 0, 1),"\n";
			substr ($plyrn, 0, 1, ord (uc substr ($string, 0, 1)) - 73); # save all-numeric version in $plyrn
		} else { # $string was all-numeric 
			my $firstchar = substr ($plyrn, 0, 1) ;
			$firstchar =~ tr/1-9/J-R/; # save first-letter-player-no in $Plyrn
			substr ($Plyrn, 0, 1, $firstchar) ;
		} 
		# print "Searching player db for player # $plyrn as well as $Plyrn.\n";
	
	} else { # entered a name, so grep for the lname, fname combo
			my $wordcount = split /\s+/, $string ; # how many words in entry? If only 1 then it's lname
			if ( $wordcount == 1 ) {
				$lname = ucfirst $string ; $fname = '';
			#	print "Searching player db for player named: first_name: $fname last_name: $lname\n";
			} else { # string contained > 1 word
			($fname, my $mname, my $oname) = split /\s+/, $string;
			$fname = ucfirst $fname ;
			$lname = defined $oname ? ucfirst $oname : ucfirst $mname;
			# print "Searching player db for player named: first_name: $fname last_name: $lname\n";
		}
	}
	
	my $plyrfile = "C:\\ACBLSCOR\\DBASE\\ACplayerNumMPs.csv";
	
	open (PLYRS, $plyrfile) or die "\"$plyrfile\": $!\n\n";
	
	if ($string =~ m/\d+/ ) { # if player num entered, search by player num
		@matches = grep /$Plyrn|$plyrn/, (<PLYRS>);
	} else { # match player name
		@matches = grep /$lname,$fname/, (<PLYRS>);
	}
	close PLYRS ;
	
	if ( scalar @matches == 0 ) {
		print "No matches found in our db for player $string.  Please try again.\n";
		exit ;
	} elsif ( scalar @matches == 1 ) {
		# print "matched: $matches[0] \n" ;
		(undef, undef, $Plyrn, my $mps, undef) = split /,/, $matches[0] ; # could be LM or not
		# create both $plyrn and $Plyrn from the match found
		$plyrn = $Plyrn ;
		my $firstchar = substr ($Plyrn, 0, 1) ;
		if ($firstchar =~ /[J-R]/ ) { # LM-style playerno
			substr ($plyrn, 0, 1, ord (uc substr ($Plyrn, 0, 1)) - 73); # save all-numeric version in $plyrn
		} else { # non-LM-style plyrn
			$firstchar =~ tr/1-9/J-R/; # save first-letter-player-no in $Plyrn
			substr ($Plyrn, 0, 1, $firstchar) ;
		}
		# print "searching all played games since 2010 for Playerno = $Plyrn as well as $plyrn\n" if $verbose ;
	} else { # more than 1 match found.  criminy, can't we just narrow this down to 1 player?
		print STDERR "matched:\n ", join " ", @matches, "\n" ;
 		print STDERR "Can ya help me narrow this down to just one player?  Please try again with just one of the matches found please.\n" ;
		exit;
	}
	return ($Plyrn, $plyrn);
}

#-----------------------------------------------------------------------------
sub FindPlayerEntry {
	my $PLAYERtofind = $_[0] ;
	my $playertofind = $_[1] ;
	# find this player in some section of this game
	my $event = -1;
	my $section="" ;
	my $pair_id="" ; 
	my $PlayerPosition=""; # first or second player in the entry (1/2)
	my $boards_played=0;
	my $award=0;
	my $flt=0;
	my $bdtop=0;
	my $movement_type="";
	my $Pard="";

	LOOP:
	foreach my $evt (0.. scalar @{$gm->{'event'}}-1 ) {
		my $sectionptr = $gm->{'event'}[$evt]{'section'} ;
		foreach my $scn (sort alpha keys %{$sectionptr }  ) {
			my %sctnhash = %{ $gm->{'event'}[$evt]{'section'}{$scn} };
			# may want to know some things about this section: Mitchell?  Howell? Indy? (yuck)

			my %plhash = %{ $gm->{'event'}[$evt]{'section'}{$scn}{'entry'} };
			foreach my $pair (keys %plhash ) {
				my $nPlayers = scalar @{$plhash{$pair}{'player'} } ;
				foreach my $position (0,$nPlayers -1) {
		  		if ( $plhash{$pair}{'player'}[$position]{'pnum'} eq $playertofind or 
		  	   		 $plhash{$pair}{'player'}[$position]{'pnum'} eq $PLAYERtofind ) { # found player in $pair at $position  
							                                                                 # in $section in entry $evt 

						$event =         $evt ;
						$section =       $scn;
						$pair_id =       $pair; 
						$PlayerPosition= $position+1;
						$boards_played = $plhash{$pair}{'nboards'};
						if (exists $plhash{$pair}{'award'}) {
							foreach my $awardcolor (0 .. (scalar @{$plhash{$pair}{'award'}{'total'} } -1)) {
								$award +=    $plhash{$pair}{'award'}{'total'}[$awardcolor]->[0] ;
							}
						}
						$flt  =          $plhash{$pair}{'strat_num'};
						$bdtop =         $sctnhash{'board_top'} ;
						$movement_type = $sctnhash{'movement_type'} ;
						$Pard = $position == 0 ? substr($plhash{$pair}{'player'}[1]{'fname'},0,1) . $plhash{$pair}{'player'}[1]{'lname'} :
						 	                       substr($plhash{$pair}{'player'}[0]{'fname'},0,1) . $plhash{$pair}{'player'}[0]{'lname'} ;
						last LOOP;
					} 
				} # positions
			} # pairs
		} # scns
	} # evts

	return ($event, $section, $pair_id, $PlayerPosition, $boards_played,
					$award, $flt, $bdtop, $movement_type, $Pard) ;
}
#-----------------------------------------------------------------------------
sub GetFinish {

	my $event        = $_[0] ;
	my $secn         = $_[1] ;
	my $pair_id      = $_[2] ;
	my $eligible     = $_[3] ;
	my $flight       = $_[4] ;
	my $nstrats      = $_[5] ;
	my $Overall_flag = $_[6] ;

	my %plhash = %{ $gm->{'event'}[$event]{'section'}{$secn}{'entry'} };
	my ($sra, $srb, $src, $ora, $orb, $orc);

		# Strat A section rank, overall rank 
		# Rank can include ties - 1/2  or 3/5.  First # is _rank_low, second # is _rank_high
		my $sral = $plhash{$pair_id}{'rank'}[0]{'section_rank_low'} ;
		my $srah = $plhash{$pair_id}{'rank'}[0]{'section_rank_high'} ;
		$sra = $sral > 0 ? $sral : '.' ; # either a number or a dot
		$sra.= $srah > 0 ? "/$srah" : '' ; # tied?
		$sra = ' NE' if $eligible == 10 and $flight == 1 ;
		my $oral = $plhash{$pair_id}{'rank'}[0]{'overall_rank_low'} ;
		my $orah = $plhash{$pair_id}{'rank'}[0]{'overall_rank_high'} ;
		$ora = $oral > 0 ? $oral : '.' ;
		$ora.= $orah > 0 ? "/$orah" : '' ;
		$ora = 'NE ' if (($eligible == 2) or ($eligible == 10)) and $flight == 1 ;

		# Strat B section rank, overall rank
		# if this player is in flight B or C, they are eligible for strat A ranking too
		if ( $flight > 1 ) { # flight B or C
			my $srbl = $plhash{$pair_id}{'rank'}[1]{'section_rank_low'} ;
			my $srbh = $plhash{$pair_id}{'rank'}[1]{'section_rank_high'} ;
			$srb = $srbl > 0 ? $srbl : '.' ; # either a number or a dot
			$srb.= $srbh > 0 ? "/$srbh" : '' ; # tied?
			$srb = ' NE' if $eligible == 10 and $flight == 2 ;
			my $orbl = $plhash{$pair_id}{'rank'}[1]{'overall_rank_low'} ;
			my $orbh = $plhash{$pair_id}{'rank'}[1]{'overall_rank_high'} ;
			$orb = $orbl > 0 ? $orbl : '.' ;
			$orb.= $orbh > 0 ? "/$orbh" : '' ;
		  $orb = 'NE ' if (($eligible == 2) or ($eligible == 10)) and $flight == 2 ;
		} else { $srb = $orb = '.' ; }

		# Strat C section rank, overall rank
		# if this player is in flight C, they are eligible for strat A & B ranking too
		if ( $flight > 2 ) { # flight C only
			my $srcl = $plhash{$pair_id}{'rank'}[2]{'section_rank_low'} ;
			my $srch = $plhash{$pair_id}{'rank'}[2]{'section_rank_high'} ;
			$src = $srcl > 0 ? $srcl : '.' ; # either a number or a dot
			$src.= $srch > 0 ? "/$srch" : '' ; # tied?
			$src = ' NE' if $eligible == 10 and $flight == 3 ;
			my $orcl = $plhash{$pair_id}{'rank'}[2]{'overall_rank_low'} ;
			my $orch = $plhash{$pair_id}{'rank'}[2]{'overall_rank_high'} ;
			$orc = $orcl > 0 ? $orcl : '.' ;
			$orc.= $orch > 0 ? "/$orch" : '' ;
		  $orc = 'NE ' if (($eligible == 2) or ($eligible == 10)) and $flight == 3 ;
		} else { $src = $orc = '.' ; }

		my $or = '' ; # overall rank
		if ( $Overall_flag ) {
			$or = $ora ;
			if ( $nstrats > 1 ) { 
				$or .= $orb ;
			}
			if ( $nstrats > 2 ) { 
				$or .= $orc ; 
			}
			$or .= '|' ;
		} 
		my $sr = $sra ; # section rank
		if ( $nstrats > 1 ) { 
			$sr .= $srb ; 
		}
		if ( $nstrats > 2 ) { 
			$sr .= $src ; 
		}
		my $finish = $or . $sr ;
		return $finish ;
}

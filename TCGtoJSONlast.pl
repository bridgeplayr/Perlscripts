#!/usr/bin/perl -w
#
# Read a New Deal club TCG results file(s), optionally extracting the HR to
# create a PBN file.  
# Produce a json file(s) with game results.  
# Make minor edits to the html, changing the filename to adhere to the ACBL
# file naming conventions (YYMMDD[MAEL][section].html)
# Modify broken links Redz, Nite, non-existent club logo png file, PBN, PDF,
# CGTutorials, FAQ, ContactUs
# Add table-markers
# Replace LoTT entries
# Replace Par contract entries
# Replace incorrect award 'Reasons' and strat rank assignments

use Getopt::Std;

my $EXIT_SUCCESS              =   0;
my $EXIT_ARG_PARSING          =  -1;
my $EXIT_FILE_ERR             =  -2;
my $EXIT_NOT_A_PDF_FILE       =  -3;
my $EXIT_UNEXPECTED_FILE_EXT  =  -4;
my $EXIT_ACBLSCORE_PARSE_ERR  =  -5;
my $EXIT_PBN_PARSE_ERR        =  -6;
my $EXIT_DDD_NOT_ON_PATH      =  -7;
my $EXIT_DDD_PARSE_ERR        =  -8;
my $EXIT_NEED_PERL_PACKAGE    =  -9;
my $EXIT_NOT_GAMEFILE_EXT     = -10;
my $EXIT_BWS_PARSE_ERR        = -11;
my $EXIT_MAKE_APPDIR_FAIL     = -12; 
my $EXIT_NO_RESULT_FILE       = -13;
my $EXIT_DDSOLVER_NOT_ON_PATH = -14;
my $EXIT_DDSOLVER_EXEC_ERROR  = -15;
my $EXIT_LEADSOLVER_NOT_ON_PATH = -114;
my $EXIT_LEADSOLVER_EXEC_ERROR  = -115;
my $EXIT_REPROCESS_ERR        = -16;
my $EXIT_BRI_PARSE_ERR        = -17;
my $EXIT_MDB_READ_ERR         = -18;
my $EXIT_NOT_GAMEFILE         = -19;
my $EXIT_MULTIPLE_EVENTS      = -20;
my $EXIT_7ZIP_ERROR           = -21;
my $EXIT_NEED_32_BIT_PERL_ERR = -22;

(my $bname = $0)      =~ s/.*[\\\/]//;
(my $SCRIPTPATH = $0) =~ s/[^\\\/]*$//;

if ( scalar(@ARGV) == 0 ) {
  
  warn "\n  Missing parameter(s)\n";
  
  warn << "DONE";

  Usage: $bname -p -d htmlfile(s)

  htmlfile  : HTML file produced by TCG
    
  Parses each TCG HTML file, and creates a json file for the associated 
  game in the same dir.  

  -p optionally creates PBN hand file: YYMMDD[MAE][Section].PBN

	-d debug msgs

DONE

  exit($EXIT_SUCCESS);
}

getopts("dp"); # if '-x' arg is entered, $opt_x is true, else false
# getopts("pf:"); # if '-p' arg is entered, $opt_p is true, else false, and
#                      '-f' expects a following argument, so $opt_f = value following '-f'
$msg = ($opt_p ? '' : "Not ") . "creating PBN file\n";
print $msg if $opt_p ;

my %GameIds  ;        # define these OUTSIDE the loop so they retain
my $thismonth = ''  ; # their values as you traverse the $htmlf loop
my $lastmonth = '0' ;

my @htmlfiles ;
my $filelist = join ' ',@ARGV;
if ($filelist =~ /\*/ ) { # if a wildcard, glob the files
	@htmlfiles = glob("$filelist");
} else {
	@htmlfiles = @ARGV ;
}


my (%MPlimits, %nPlayers, $gameid); 
my @sortedhtmlfiles = sort @htmlfiles ;
my $nRestrictedPairs = 0 ;

# print join ',',@htmlfiles,"  $filelist\n";
# print join ',',@ARGV,"\n";
if ((scalar @htmlfiles) > 1) {
	# Scan the filelist for multile games with the same date & MAE designator.
	# These games comprise multiple sections of the same game, thus expanding the
	# unlimited strat's pair count in the open game.  Use grep to save the number
	# of players in each game in %nPlayers{$GameId}, and capture their strats in hash
	# %MPlimits{$GameId}[0,1,2] = [$mplimitA,$mplimitB,$mplimitC] 
	# You need to identify the restricted section as 'B', and the open section as 'A'.

  my ($gameid1, $gameid2, $gameidA, $gameidB, @filecontents);

	#debug
	print "All files, sorted:\n",join "\n",@sortedhtmlfiles,"\n\n";

	while (my $fn = shift (@sortedhtmlfiles)) {
		($clubdir, $gameid, $date, $MAE) = parseFilename($fn);
		$gameid1 = $gameid . $MAE ;

		# almost always correct that section A fn sorts first, since its start time 
		# is usually earlier than an (almost) concurrent limited-section start time
		$gameidA = $gameid1 . 'A' ;

		my $nextfn = shift (@sortedhtmlfiles);
		($clubdir, $gameid, $date, $MAE) = parseFilename($nextfn);
		$gameid2 = $gameid . $MAE ;

		# debug
		print "Comparing files:\n\t$fn\n\t$nextfn\n";

		# is $nextfn same gameid as $fn? Compare gameid w/o section
		if ($gameid1 eq $gameid2) { # same game, 2 sections

			$gameidB = $gameid2 . 'B' ;

			my @mplimitstr;
			open (SCTNA, "$fn") or die "$fn: $!\n";
			@filecontents = <SCTNA>;
			close (SCTNA); 
			$nPlayers{$gameidA} = grep /:recap/, @filecontents ; # player count
			@mplimitstr         = grep /MP LIMITS/, @filecontents ; # Alas, finds string twice for Mitchell game
			#debug
			($MPlimits{$gameidA}[0], 
			 $MPlimits{$gameidA}[1], 
			 $MPlimits{$gameidA}[2] ) = $mplimitstr[0] =~ /MP LIMITS[>&gt;]*\s+(\w+)\/?(\d*)\/?(\d*)\s+\|/ ;
# print "\t\tA MP LIMITS= $mplimitstr[0] -> $MPlimits{$gameidA}[0]\/$MPlimits{$gameidA}[1]\/$MPlimits{$gameidA}[2]\n";

			open (SCTNB, "$nextfn") or die "$nextfn: $!\n";
			@filecontents = <SCTNB>;
			close (SCTNB);
			$nPlayers{$gameidB} = grep /:recap/, @filecontents ;
			@mplimitstr         = grep /MP LIMITS/, @filecontents ;
			#debug
			($MPlimits{$gameidB}[0], 
			 $MPlimits{$gameidB}[1], 
			 $MPlimits{$gameidB}[2] ) = $mplimitstr[0] =~ /MP LIMITS[>&gt;]*\s+(\w+)\/?(\d*)\/?(\d*)\s+\|/ ;
# print "\t\tB MP LIMITS= $mplimitstr[0] -> $MPlimits{$gameidB}[0]\/$MPlimits{$gameidB}[1]\/$MPlimits{$gameidB}[2]\n";

			#debug
			print "Processing 2-section game: $gameidA & $gameidB\n\n" ;
			printf "\tSctnA= %s with %s players with MP LIMITS> %s\/%s\/%s\n",
				$gameidA, $nPlayers{$gameidA}, $MPlimits{$gameidA}[0],
				$MPlimits{$gameidA}[1], $MPlimits{$gameidA}[2];
			printf "\tSctnB= %s with %s players with restricted MP LIMITS> %s\/%s\/%s\n\n",
				$gameidB, $nPlayers{$gameidB}, $MPlimits{$gameidB}[0],
				$MPlimits{$gameidB}[1], $MPlimits{$gameidB}[2];

			# print "REMAINING files, sorted:\n",join "\n",@sortedhtmlfiles,"\n\n";
			next; # don't fall thru to the 'unshift'
		}
		unshift (@sortedhtmlfiles, $nextfn); # put 2nd fn back if $fn was a single section
		print "Processing single section game: $gameidA\n\n" ;
		# print "REMAINING files, sorted:\n",join "\n",@sortedhtmlfiles,"\n\n";
	}
}

#debug
#exit;

	my (%event, %hd, $pairsstr, @boarddata );
	our %pairs ; # make global for easy use in subs
	my ($clubdir, $date, $MAE, $hour) ;
	my %thisDeal;
  my ($phd, $winnersPlayersBlock) ;
	#    $phd->{$bnum}{'west'}  = "xxx.xxx.xxx.xxxx"  "spades.hearts.diams.clubs"
	#    $phd->{$bnum}{'north'} =        "
	#    $phd->{$bnum}{'east'}, =        "
	#    $phd->{$bnum}{'south'} =        "
	 
my $isMitchell = 0;
my $isHowell   = 0;
my $bnum ;

foreach my $htmlf (@sortedhtmlfiles) {

	# $htmlf = sprintf "\'%s\'",$htmlf ;
	print STDERR "\n\tProcessing input file $htmlf\n";

	# limit the sample for debug
	# next unless ($htmlf =~ /2023-01/) ;

  %pairs = () ; #initialize for each game

  ($clubdir, $gameid, $date, $MAE) = parseFilename($htmlf);

	# final Corvallis BBO game was 2021-07-05, so don't do any Corvalis results after that - 
	# they've already been done manually!
	next if ($clubdir =~ /Corvallis_results/ and substr($gameid,0,6) > 210705) ;

	# misc json event hash keys with constant value
	$event{'scoring'}  = 'Matchpoints';
	$event{'gametype'} = 'pairs';
	$event{'director'} = 'BBO';
	$event{'hasPct'} = 1;
	$event{'hasOverallRanks'} = 0;
	$event{'isMultiSession'} = 0;
	$event{'finalAwards'} = 1;
	$event{'sanction'} = '';

	$event{'mplimits'} = [] ;

	$gameid  = $gameid . $MAE ;
	my $gmid = $gameid ; # gmid omits section for PDF & PBN files 
	my $PBNexisted = 0 ;

	$thismonth = substr ($gameid,2,2) ; 
	my $thisyear = '20' . substr ($gameid,0,2);
	# give your memory manager a break - clear the keys of %GameIds each month
	%GameIds = () if $thismonth ne $lastmonth;

	my $sectionname ;
	if (exists $GameIds{$gameid} ) { # if a duplicate, use Section B..., since BBO does not create sections
	  push(@{ $event{'sections'} }, 'B') ; # is a duplicate BBO game, open + 299er maybe
	  $gameid .= 'B';
	  $sectionname = ${$event{'sections'}}[1] ; # Prepend this section designator the pairid!
  } else {
		# initialize these if starting a new game (i.e. not section B)
	  %hd = ();
		@boarddata = ();
		$pairsstr = ''; 
		$winnersPlayersBlock = '';
    @{ $event{'sections'}} = (); # initialize the array
		$GameIds{$gameid} = '';
	  push(@{ $event{'sections'} }, 'A') ; # not a duplicate game (so far)
	  $gameid .= ${$event{'sections'}}[0]; 
	  $sectionname = ${$event{'sections'}}[0] ; # Prepend this section designator the pairid!
	}
	$event{'GameId'} = $gameid;

	my ($clubpath) = $htmlf =~ /(\w+_results\\\d+\\\d+\\)/ ;
	my $ACBLresultfn =
	  "H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\" .
	    $clubpath . $gameid . '.htm' ;
	open (RESULTS, "$htmlf") or die "$htmlf: $!\n";
  open (ACBLRESULTS, ">$ACBLresultfn") or die "$ACBLresultfn : $!\n";

	print STDERR "\n\tProducing output file $ACBLresultfn\n";

	my $pbnf    = 
	"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\" . 
	$clubdir . '\\'. $thisyear . '\\' . $thismonth . '\\' . $gmid . '.pbn' ;
	my $dmfname = 
	"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\" . 
	$clubdir . '\\'. $thisyear . '\\' . $thismonth . '\\' . $gameid . '.json' ;

	my $HCPdata ; # list of HCP by hand, for each bd, inserted into js func with same name


	# Are we reading hands from PBN file, or gathering hands as-we-go?

	# Regardless of opt_p, search for a PBN file for this game. If it has
	# non-zero length then this may be a second pass of 2-section game where we
	# are creating the PBN file, and the PBN for section A has been created.
	# debug
	if (-s $pbnf) {
    $PBNexisted++ ;
	  print STDERR "\n\tReading PBN file $pbnf\n";
    $phd = readPBN("$pbnf");

		# If deals were read from a GIB or PBN file, the double dummy results may
		# already be present for all deals.
		if ($phd) {
			my $haveAllDD = 1; my $suspectDD = 1;
			for my $hnum (sort {$a <=> $b} keys %$phd) {
				# my $dd = $$phd{$hnum}{'dd'};
				my $dd = $$phd{$hnum}{'gibdd'};
				if ( $haveAllDD && (!$dd || $dd =~ /-/) ) { $haveAllDD = 0; }
				if ( $suspectDD && defined $dd) {
					for (my $i = 0; $i < 20; $i += 2) {
						# 2-6 E-W is 7-11 tricks N-S ($dd values are tricks N-S can take)
						if ( substr($dd,$i,1) =~ /7|8|9|A|B/ ) { $suspectDD = 0; last; }
						if ( substr($dd,$i+1,1) =~ /[2-6]/ ) { $suspectDD = 0; last; }
					}    
				}
			}
			if (!$haveAllDD || $suspectDD) {
				if ($haveAllDD && $suspectDD) {
					print STDERR <<"DONE";
Double dummy results were found for all hands but they appear to be inaccurate.
because no contract played by any seat on any hand makes 2-6 tricks. This may
be because the file was produced by Dealmaster Pro which does not always
compute double dummy results for all contracts from all seats.
	 
DONE
	
					printf STDERR "Performing double dummy analysis for %d boards. " .
					"(may take a minute or so)\n", scalar(keys %$phd);
				}
				if ($^O eq 'MSWin32' || $^O eq 'darwin') {
					$phd = invokeDDsolver($phd);
				}
			}
			$HCPdata = buildHCPdataString($phd);
			%hd = %$phd;
		}
  }

	if ($opt_p) { # create hands on-the-fly
		# Beware of overwriting a hand file when there are 2 sections, each of
		# which may have played a different number of hands, because depending on
		# which section your read last, you may overwrite a file with the greater
		# number of deals with a file with a smaller number of deals.  So check if
		# the hand file already exists.  
		# If not exists, open "write" (>).  
		# If file existed, open with "append to" (>>) and, when reading section B deals,
		# suppress writing a deal that exists already in the %hd hash.  Write only if
		# it's a new deal.

		if ($PBNexisted) {
	    open (PBN, ">>$pbnf") or die "$pbnf: $!\n";
	    print STDERR "\n\tAppending to PBN file $pbnf\n";
		} else {
	    open (PBN, ">$pbnf") or die "$pbnf: $!\n";
	    print STDERR "\n\tProducing PBN file $pbnf\n";

			# print some header info
			(my $clubname = $clubdir) =~ s/_results//;
			my $tod = $MAE eq 'M' ? 'Morning' : $MAE eq 'A' ? 'Afternoon' : $MAE eq 'E' ? 'Evening' : 'Interplanetary';
			print PBN "% Generated by TCGtojson.pl (Rick Garvin Corvallis, OR following Matthew Kidd, San Diego, CA)\n";
			print PBN "% Results for $tod game at ACBL Club Corvallis $clubname Bridge Club\n";
		}
	}


	# Avoid repetitive calls to 'invokeLeadSolver' for the same denomination
	# contract from the same seat for the same hand by using storing the result
	# in this hash
	my %LeadAnalysis; 

	my ($prevAnalysis, $prestr, $dir, $suit, $cards, $bd_cntr);

	my ($pairid, $pnum1, $pnum2, $flt, $rnk1o, $rnk2o, $rnk3o, $rnk1s, $rnk2s, $rnk3s, $score, $pct, $award, $color);

	while (<RESULTS>) {
	# Read each line of the HTM results file, glean information necessary to
	# create the json file description of the game, and make a few changes to
	# the HTM file as you go.  After making a change, decide whether to pass the
	# line through, or to replace it.  Replacing means 'print ACBLRESULTS; next;'  
	# whereas, if you are simply gleaning, be sure the line gets printed
	# to ACBLRESULTS before you go to 'next;'

	  # replace '.tablecloth' css block
		if (/\.tablecloth/ ... /green/ ) { # beginning tablecloth css section
			if (/green/) { # discard all else
			  my $nextline = <RESULTS>; #advance to next line
			  print ACBLRESULTS <<"END";
.tablecloth {
  /* Absolutely positioned relative to eastwrapper */
	position: absolute;
  /* width: 1.8em; */
  width: 1.6em;
  /* height: 1.8em; */
  height: 3.2em;
  /* left: -2.8em; */
  left: -3.1em;
  top: 1.1em; 
  background-color: green;
  z-index:-1;
}
.Wvul {
  /* Absolutely positioned relative to eastwrapper */
  position: absolute;
  width: 0.4em;
  height:0.8em;
  left: -3.0em;
  top: 2.3em;
  background-color: red;
  z-index:1;
}
.Evul {
  /* Absolutely positioned relative to eastwrapper */
  position: absolute;
  width: 0.4em;
  height:0.8em;
  left: -2.0em;
  top: 2.3em;
  background-color: red;
  z-index:1;
}
.Nvul {
  /* Absolutely positioned relative to eastwrapper */
  position: absolute;
  width: 0.6em;
  height:0.4em;
  left: -2.6em;
  top: 1.1em; 
  background-color: red;
  z-index:1;
}
.Svul {
  /* Absolutely positioned relative to eastwrapper */
  position: absolute;
  width: 0.6em;
  height:0.4em;
  left: -2.6em;
  top: 3.9em;
  background-color: red;
  z-index:1;
}
END
        next; # don't fall thru to the print ACBLRESULTS
      } else  # discard original css for .tablecloth
			{ 
				next; # skip any line not matching /green/
			} 
		}

		# replace func recap, add func playernameLookup, func options
		if ( /function recap/ .. /d\.close/ ) {
			if (/d\.close/) {
				my $nextline = <RESULTS>; # advance file ptr 1 line to '}'
				my $TCGfuncs = $SCRIPTPATH . 'TCGinclude.js';
				insertFile($TCGfuncs);
				next; # do not fall thru to print ACBLRESULTS 
			} else  { 
				next; # discard each $_ line
      } 
		}

    # replace makeable contracts
		# ddmakeshand requires 'gibdd' hash in %hd.  If not there, call
		# invokeDDsolver
		# fingers crossed that we have the correct $bnum ...
		if ( /class=\"DDmakes/ .. /<\/table>/ ) { 
			if (/class=\"DDmakes/ ) {
				my $ddmakes = ddmakeshand($hd{$bnum});
				print ACBLRESULTS $ddmakes;
			}
			next; # don't print any of the original lines
		}

    # replace LoTT par scores and par Contracts
		if ( /\"lott_par_copyaids/ ) { 
			my ($dealer, $vul) = dealerVul($bnum);

			$phd = \%hd;
      ($phd->{$bnum}{'totalTricks'}, $phd->{$bnum}{'totalTrumps'}) = 
		    LoTTstats($hd{$bnum}{'west'}, $hd{$bnum}{'north'}, 
								  $hd{$bnum}{'east'}, $hd{$bnum}{'south'}, $hd{$bnum}{'gibdd'});

      ($phd->{$bnum}{'parNS'}, $phd->{$bnum}{'parEW'}, $phd->{$bnum}{'parHTML'},
       $phd->{$bnum}{'parContracts'}) = par($phd->{$bnum}, $vul);

		  my $lottadj = $hd{$bnum}{'totalTricks'} - $hd{$bnum}{'totalTrumps'};

			print ACBLRESULTS ; # print the matching line
		  print ACBLRESULTS '    <td>', 'LoTT: ', $hd{$bnum}{'totalTricks'}, ' - ', $hd{$bnum}{'totalTrumps'},
      ' = ', ($lottadj > 0 ? '+' : ''), $lottadj, '<br>'; 

			print ACBLRESULTS $hd{$bnum}{'parHTML'}, '</td>', "\n";
			my $removethisline = <RESULTS>;
			next ;
		}

		# Comment the non-existent 277004.png link and replace it with the club
		# name and some extra lines
		if ( /ClubLogos\/production\/277004/ ) {
			chomp;
			my $line = $_ ;
			print ACBLRESULTS "<!-- ",$line," --->\n";
			$line =~ s/Redz -/Redz (Aft)<br>/i;
			$line =~ s/Nite -/Nite (Eve)<br>/i;
			$line =~ s/<img src=https:\/\/s3\.amazonaws\.com\/cdn\.acbl\.org\/ClubLogos\/production\/277004\.png width="200">/<br>Corvallis New Deal Bridge Club/;
			print ACBLRESULTS "$line\n";
			next ;
		}

		# Convert the inoperable links to PDF and PBN files you downloaded 
		# from the TCG club website, along with the HTM results file
		if ( />PDF</ ) {
			print ACBLRESULTS 
			"Download hands in <a href=\"$gmid\.pbn\">PBN</a> or <a href=\"$gmid\.pdf\">PDF</a> format ";
			print ACBLRESULTS 
			'(Right click and choose &ldquo;Save Link As...&rdquo; in Firefox or &ldquo;Save Target As...&rdquo; in IE)<br>',"\n" ;
			next ; # don't let this drop thru and print this line again
		}

    # disply logo but fix link '/'
		if ( /CGLogoSmallWhite\.png/ ) { 
			print ACBLRESULTS 
"              <li><a href=\"https:\/\/TCGCloud.BridgeFinesse.com\"><img src=\"https:\/\/TCGCloud.BridgeFinesse.com\/CGLogoSmallWhite.png\" alt=\"The Common Game Home\" width=\"167\" height=\"83\"><\/a><\/li>\n";
      my $nextline = <RESULTS>; # skip this line
			next ; # don't fall thru
		}

		# add space after Welcome to 
		if ( /Welcome to The/ ) {
			print ACBLRESULTS "				<h2><br>Welcome to The Common Game</h2>\n";
			next ;
		}

    # add TCGsite prefix to links 
		if ( /CGTutorials/ ) {
			print ACBLRESULTS 
"          <li><a href=\"https://TCGCloud.BridgeFinesse.com/CGTutorials.html\" class=\"btn btn-warning\">Site Tutorials</a></li>\n";
			print ACBLRESULTS 
"          <li><a href=\"https://TCGCloud.BridgeFinesse.com/CGFAQ.html\" class=\"btn btn-warning\">FAQ</a></li>\n";
			print ACBLRESULTS 
"          <li><a href=\"https://TCGCloud.BridgeFinesse.com/CGContactUs.html\" class=\"btn btn-warning\">Contact Us</a></li>\n";
      my $foo = <RESULTS>; # skip line with CGFAQ
      $foo = <RESULTS>; # skip line with CGContactUs
			next ; # don't fall thru
		}

    # comment 'show faces' button since we don't have access to the TCG face files 
		if ( /<form action="#">/ ) { 
			my $nextline;
			print ACBLRESULTS "<!--\n";  # start of comment
			print ACBLRESULTS ;
			for (my $i=1; $i<=3; $i++) { # print next 3 lines
			  $nextline = <RESULTS>;
			  print ACBLRESULTS "$nextline";
      }
			print ACBLRESULTS "-->\n"; # end of comment
			next ; # don't fall thru
		}

		########################################################################################################
		# Fix rank assignment in Winners list from trailing PLAYER info Save each
		# line in winnersPlayersBlock until the end, then spit it all out.  Must
		# do this because winners finish is sometimes shown as Yth Y, which is
		# correctable, but only AFTER reading following lines of player info.
		# Sheesh.  C'mon, TCG. 
		my $hasOveralls ;
		if (/class="winnersWrapper/ .. /<\/pre>/ ) { # Winners list + player list enclosure
			my $line = $_ ;
			next if $line =~ /^$/  ;

			# glean from the player list block 
			# "No Name                   Name                   |Flt|..."
			# "------------------------------------------------- --- ..."
			#   <a href ..... 
			#           {good stuff here}
			#            ...
			#                                           Totals..."
			
			if (/No Name/ .. /Totals/) {
				$line = $_ ;
				if ( ($line =~ /No Name/) or ($line =~ /Totals/) or ($line =~ /----/) ) {
					$winnersPlayersBlock .= $line ; # save this line
					next ; # No further processing required
				}
			  $winnersPlayersBlock .= $line ;
				my $separatorCount = $line =~ s/\|/|/g; # return is number of matches if g option (instead of true/false, like m// returns)
				$hasOveralls = $separatorCount == 2 ? 1 : 0 ;
				if ($hasOveralls) {
					$matchstring =
	"recap\\('(\\w+)'.*?show\\((\\d{0,7}),.*?show\\((\\d{0,7}),.*?span>\\s+(\\w)\\s+([.\\d]*)\\s*([.\\d]*)\\s*([.\\d]*)\\s*\\|\\s+([.\\d]*)\\s*([.\\d]*)\\s*([.\\d]*)\\s*\\|\\s+(\\d+\\.\\d+)\\s+(\\d+\\.\\d+)\\s*(\\d*\\.?\\d*)\\(?(\\w*)\\)?";
				} else { # section only awards
				$matchstring =
	"recap\\('(\\w+)'.*?show\\((\\d{0,7}),.*?show\\((\\d{0,7}),.*?span>\\s+(\\w)\\s+([.\\d]*)\\s*([.\\d]*)\\s*([.\\d]*)\\s*\\|\\s+(\\d+\\.\\d+)\\s+(\\d+\\.\\d+)\\s*(\\d*\\.?\\d*)\\(?(\\w*)\\)?";
				}

	      if (/$matchstring/) {
					# save all captured matches before they get smushed by the following s/// instructions
					$pairid = $1;
					$pnum1  = $2;
					$pnum2  = $3;
					$flt    = $4;
					$rnk1s  = $5;
					$rnk2s  = $6;
					$rnk3s  = $7;
					if ($hasOveralls) {
						$rnk1o  = $5;
						$rnk2o  = $6;
						$rnk3o  = $7;
						$rnk1s  = $8;
						$rnk2s  = $9;
						$rnk3s  = $10;
						$score  = $11;
						$pct    = $12;
						$award  = $13;
						$reason  = $14;
					} else {
						$rnk1o  = '';
						$rnk2o  = '';
						$rnk3o  = '';
						$score  = $8;
						$pct    = $9;
						$award  = $10;
						$reason  = $11;
					}
					if ($reason =~ /^[ABC]/) {
						$reason = 'S'.$reason ; # prepend 'S' to reason if 'O' not present ;
					}
					$pairid =~ s/A/B/ if $sectionname eq 'B'; # hosed if more than two sections!!
					if ($isHowell) {
						$pairid =~ s/NS// ; # excise 'NS' 'A9NS'->'A9'
					}
					$pairid =~ s/NS/N/ ; # occasional screwup
					$pairid =~ s/EW/E/ ; # occasional screwup
					$pairs{$pairid}{'pnum1'} = $pnum1 ;
					$pairs{$pairid}{'pnum2'} = $pnum2 ;
					$pairs{$pairid}{'Flt'}    = defined $flt ? $flt : '?' ; 
					$pairs{$pairid}{'Rnk1S'}  = $rnk1s;
					$pairs{$pairid}{'Rnk2S'}  = $rnk2s if defined $rnk2s;
					$pairs{$pairid}{'Rnk3S'}  = $rnk3s if defined $rnk3s;
					$pairs{$pairid}{'Rnk10'}  = $rnk1o if defined $rnk1o;
					$pairs{$pairid}{'Rnk20'}  = $rnk2o if defined $rnk2o;
					$pairs{$pairid}{'Rnk30'}  = $rnk3o if defined $rnk3o;
					$pairs{$pairid}{'Score'}  = $score if defined $score;
					$pairs{$pairid}{'Pct'}    = $pct if defined $pct;
					$pairs{$pairid}{'Award1'} = $award if defined $award;
					$pairs{$pairid}{'color1'}  = 'Blk' ; # BBO does not include color; always check Live for Clubs to get correct color when STaC, etc
					$pairs{$pairid}{'reason'} = $reason if defined $reason;
				}
				# if ($opt_d) {
				#  if ($hasOveralls) {
				#    print "$pairid-$flt $pnum1 $pnum2 $rnk1o $rnk2o $rnk3o $rnk1s $rnk2s $rnk3s score=$score pct=$pct award=$award reason=$reason\n";
				#  } else {
				#    print "$pairid-$flt $pnum1 $pnum2 $rnk1s $rnk2s $rnk3s score=$score pct=$pct award=$award reason=$reason\n" ;
				#  }
				# }

			next ;
      }

			my (
				  %NSsortedpids, %EWsortedpids, %sortedpids, $pNSsortedpids, $pEWsortedpids, $psortedpids, 
				  %NSdepth,      %EWdepth,      %depth, 
					%NSPlaces,     %EWPlaces,     %Places,     $pNSPlaces,   $pEWPlaces,   $pPlaces, 
					%myNSAwards,   %myEWAwards,   %myAwards,   $pNSmyAwards, $pEWmyAwards, $pmyAwards,  
					%NSRank,       %EWRank,       %Rank,       $pNSRank,     $pEWRank,     $pRank, 
					%NSAwd,        %EWAwd,        %Awd,        $pNSAwd,      $pEWAwd,      $pAwd, 
					%NSRsn,        %EWRsn,        %Rsn,        $pNSRsn,      $pEWRsn,      $pRsn, 
					%NSRanked,     %EWRanked,     %allRanked,  $pNSallRanked, $pEWallRanked, $pallRanked, 
					%NSPts,        %EWPts,        %Pts,        $pNSPts,      $pEWPts,      $pPts,
				  %NSprcnt,      %EWprcnt,      %prcnt,      $pNSprcnt,    $pEWprcnt,    $pprcnt,
				  %NSpids,       %EWpids,       %pids );     

			# loners - not NS/EW specific vars
			my $specialFactor = 1 ;
			my (@mplimits, $pmplimits, $pstratlist, $ppairs, @sortedAllRanked)	;

			if ( /<\/pre>/ ) {
			  # We are at the last line of the (usually defective) Winner list and Player block.
			  # Replace 'Yth Y' along the way if necessary

			  $winnersPlayersBlock .= $line ; # add this last line

				push @mplimits, @{$event{'mplimits'}} ;
				# Construct @stratlist
				@stratlist = scalar @mplimits == 1 ? ('A') :
				               scalar @mplimits == 2 ? ('A', 'B') :
											   scalar @mplimits == 3 ? ('A', 'B','C') : '?';

				# If Mitchell, separate NS players from EW players and assign ranking to each pair in each group,
				# but only to the depth of award for their flight.

				# Assign pair counts to each group: $prcnt{$flt} if One Winner, or $NSprcnt{$flt} and $EWprcnt{$flt} if Mitchell
				# Create separate list of NSpids & EWpids if Mitchell
				if ($isMitchell) {
					foreach my $pid (keys %pairs) {
						if ($pid =~ /N/) {
							$flt = $pairs{$pid}{'Flt'};
							$NSprcnt{'A'}++ ;
							$NSprcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
							$NSprcnt{'C'}++ if ($flt eq 'C') ;
					    push (@{$NSpids{$flt}}, $pid) ;
						} elsif ($pid =~ /E/) {
							$flt = $pairs{$pid}{'Flt'};
							$EWprcnt{'A'}++ ;
							$EWprcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
							$EWprcnt{'C'}++ if ($flt eq 'C') ;
					    push (@{$EWpids{$flt}}, $pid) ;
						}
					}

				  # within each strat, sort list of pair_ids by score
					foreach my $flt (@stratlist) {
					  @{$NSsortedpids{$flt}} = sort {$pairs{$b}{'Score'} <=> $pairs{$a}{'Score'}} (@{$NSpids{$flt}} ); # sort descending
					  @{$EWsortedpids{$flt}} = sort {$pairs{$b}{'Score'} <=> $pairs{$a}{'Score'}} (@{$EWpids{$flt}} ); # sort descending
					}

					# calculate the award list - 
					# If this is an open game (unlimited strat A), add tblcnt from a restricted game if it exists
					# We will always assume open section is 'A', and any restricted section is 'B'.  
					# (May need to rethink that assumption.)
          if ($sectionname eq 'A') {
					  my $gmidB = $gameid =~ s/\w$/B/ ;

						#debug for 5/1 game.  add 2 tables from ltd section B
						$nPlayers{$gmidB} = 4 ;

					  if (defined $nPlayers{$gmidB} ) { 
							if ($opt_d) {print "adding $nPlayers{$gmidB} players from section $gmidB\n";}
					    $NSprcnt{'A'} = $NSprcnt{'A'} + $nPlayers{$gmidB}/2 ;
					    $EWprcnt{'A'} = $EWprcnt{'A'} + $nPlayers{$gmidB}/2 ;
						}
					}

					$specialFactor = 1.0 ;
					$pNSprcnt = \%NSprcnt ;
					$pEWprcnt = \%EWprcnt ;
					$pmplimits = \@mplimits;
					$pstratlist = \@stratlist;
					%NSmyAwards = calcAwards($specialFactor, $pNSprcnt, $pstratlist, $pmplimits) ; # %NSmyAwards{'A'}{1} = 1.4 e.g.
					%EWmyAwards = calcAwards($specialFactor, $pEWprcnt, $pstratlist, $pmplimits) ; # %EWmyAwards{'B'}{1} = 0.8 e.g.

					# How accurately did we calculate the Awards?
					my $ratio=1 ;
					# sanity check for myAwards, compare TCG first place strat A award with the calculated first place strat A award 
					if ($pairs{${$NSsortedpids{'A'}}[0]}{'Award1'} != $NSmyAwards{'A'}{1} ) {
            $ratio = $pairs{$NSsortedpids{'A'}[0]}{'Award1'} / $NSmyAwards{'A'}{1} ;
						$ratio = sprintf("%5.2f", $ratio) ;
						$specialFactor = $ratio ; # might be a special game - diff award and depth of award
						# print "Mismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
						# print "Strat A 1st place is $sortedpids{'A'}[0] ? Their Award is $pairs{$sortedpids{'A'}[0]}{'Award1'} ?\n" ;
						# print "my calc for 1st place in strat A is $myAwards{'A'}{1} ?\n";
						# print "Is this a special game?  What now, genius?\n\n";
					} else { # matched !
						if ($opt_d) {
						  print "\tYour awards (for first place, anyway), match TCG.  Nice going ace.\n\n";
						}
					}

					# ?? here is where you can run calcAwards a second time with a new value for specialFactor in case you didn't get it
					# right the first time
					if ($ratio != 1) {
						$specialFactor = $ratio ;
						%NSmyAwards = calcAwards($specialFactor, $pNSprcnt, $pstratlist, $pmplimits) ; # %NSmyAwards{'A'}{1} = 1.4 e.g.
						%EWmyAwards = calcAwards($specialFactor, $pEWprcnt, $pstratlist, $pmplimits) ; # %EWmyAwards{'B'}{1} = 0.8 e.g.
						# second time around, check 1st place strat B award
            my $ratio = $pairs{$NSsortedpids{'B'}[0]}{'Award1'} / $NSmyAwards{'B'}{1} ;
						$ratio = sprintf("%5.2f", $ratio) ;
						if ($ratio != 1.0) { # still didn't it right.
							$specialFactor = $ratio ; # must be a special game - diff award and depth of award
							# print "Mismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
							# print "Strat B 1st place is $sortedpids{'A'}[0] ? Their Award is $pairs{$sortedpids{'B'}[0]}{'Award1'} ?\n" ;
							# print "my calc for 1st place in strat B is $myAwards{'B'}{1} ?\n";
							# print "Is this a special game?  What now, genius?\n\n";
						} else { # matched !
							# if ($opt_d) {
								print "\tSecond chance - your awards (for NS first place, B, anyway), match TCG.  Nice going ace.\n\n";
							# }
						}
					}

					# assume 40% depth of award
					foreach my $flt (@stratlist) {
						$NSdepth{$flt} = sprintf("%2.0f", 0.4 * $NSprcnt{$flt} );
						if   ($NSprcnt{'C'} == 3 )                      { $NSdepth{'C'} = 2; } # an apparent exception to 40% rule
						for my $finish (1..$NSdepth{$flt}) {
							push (@{$NSPlaces{$flt}}, $finish);
						}
						# sometimes must use this formula for depth
						# if ( $specialFactor ) { # special game; modify top flight only; weird online game rule
						# 	if ($prcnt{'A'} >= 10 )                     { $depth{'A'} = 6; next ;}
						# 	if ($prcnt{'A'} >= 7 and $prcnt{'A'} <= 9 ) { $depth{'A'} = 5; next ;}
						# 	if ($prcnt{'A'} == 5 or $prcnt{'A'} == 6 )  { $depth{'A'} = 4; next ;}
						# 	if ($prcnt{'A'} == 4 )                      { $depth{'A'} = 3; next ;}
						# 	if ($prcnt{'A'} == 3 )                      { $depth{'A'} = 2; }
						# }
						$EWdepth{$flt} = sprintf("%2.0f", 0.4 * $EWprcnt{$flt} );
						if   ($EWprcnt{'C'} == 3 )                      { $EWdepth{'C'} = 2; } # an apparent exception to 40% rule
						for my $finish (1..$EWdepth{$flt}) {
							push (@{$EWPlaces{$flt}}, $finish);
						}
					}

					if ($opt_d) { # since depth depends on how many players in each strat, which might be different 
												# between NS and EW, keep separate NSdepth and EWdepth
						print "\n\tNS/EW Depth of Award\n";
						print "\t A\t B\t C\n";
						print "\t$NSdepth{'A'}\t$NSdepth{'B'}\t$NSdepth{'C'}\t\n";
						print "\t$EWdepth{'A'}\t$EWdepth{'B'}\t$EWdepth{'C'}\t\n";
					}

					$pNSPlaces  = \%NSPlaces  ;
					$pEWPlaces  = \%EWPlaces  ;
				  # rank pair_ids by flt, by score: $allRanked{$pid}{$flt} = $rankstring [2 or 3/4 or 1/3]
					$pNSsortedpids = \%NSsortedpids;
					$pEWsortedpids = \%EWsortedpids;
					$ppairs = \%pairs ;
				  %NSallRanked = rankPairs  ($pNSPlaces, $pstratlist, $pNSsortedpids, $ppairs) ;
				  %EWallRanked = rankPairs  ($pEWPlaces, $pstratlist, $pEWsortedpids, $ppairs) ;


					# combine ranked NS & EW pairs into %allRanked hash, then sort by score so that we can create
					# the winners list; 
					foreach my $pid (keys %NSallRanked) {
						$allRanked{$pid} = $NSallRanked{$pid} ;
					}
					foreach my $pid (keys %EWallRanked) {
						$allRanked{$pid} = $EWallRanked{$pid} ;
					}
					@sortedAllRanked = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } keys %allRanked ;

					$pNSallRanked = \%NSallRanked ;
					$pEWallRanked = \%EWallRanked ;
					$pNSmyAwards  = \%NSmyAwards  ;
					$pEWmyAwards  = \%EWmyAwards  ;
					($pNSPts, $pNSRank, $pNSAwd, $pNSRsn) = rankAwardReason ($pNSallRanked, $pNSsortedpids, $ppairs, $pstratlist,
						$pNSPlaces, $pNSmyAwards ) ;
					($pEWPts, $pEWRank, $pEWAwd, $pEWRsn) = rankAwardReason ($pEWallRanked, $pEWsortedpids, $ppairs, $pstratlist,
						$pEWPlaces, $pEWmyAwards ) ;

					%NSPts  = %{$pNSPts} ;
					%EWPts  = %{$pEWPts} ;
					%NSRank = %{$pNSRank} ;
					%EWRank = %{$pEWRank} ;
					%NSAwd  = %{$pNSAwd} ;
					%EWAwd  = %{$pEWAwd} ;
					%NSRsn  = %{$pNSRsn} ;
					%EWRsn  = %{$pEWRsn} ;

					# assign section ranking, award, and reason for each NSpair

					# if ($opt_d) {
						print "\n\t\t Winners list\n";
						print "\n\n# Place pid \tscr \tFlt \tRnk1 \tRnk2 \tRnk3\tAwdA\tAwdB\tAwdC\tAward(Rsn)\n" ;
						my $place = 0 ;
						foreach my $pid (@sortedAllRanked) {
							if ($pid =~ /N/) {
								$Awd = defined $NSAwd{$pid} ? $NSAwd{$pid} : '';
								$Rsn = defined $NSRsn{$pid} ? "\(S$NSRsn{$pid}\)" : '';
							} else {
								$Awd = defined $EWAwd{$pid} ? $EWAwd{$pid} : '';
								$Rsn = defined $EWRsn{$pid} ? "\(S$EWRsn{$pid}\)" : '';
							}
							next if ! $Awd ;
							$place++ ;
							my $score   = $pairs{$pid}{'Score'};
							my $flt     = $pairs{$pid}{'Flt'} ;
							print "#  $place   $pid \t$score \t$flt ";
							foreach my $f (@stratlist) {
								$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '     ' ;
								$Pts{$f} = defined $Pts{$pid}{$f} ? $Pts{$pid}{$f} : '      ' ;
							}
							print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}\t$Pts{'A'}\t$Pts{'B'}\t$Pts{'C'}\t$Awd$Rsn\n";
						}

						my $bdsPlayed ;
						foreach my $bnum (sort {$a <=> $b} keys %hd) {
							if ( defined $hd{$bnum}{'results'} ) {
								$bdsPlayed++;
							}
						}
						my $maxScore  = $bdsPlayed*$event{'top'} ;
						print "bdsPlayed=$bdsPlayed; maxScore=$maxScore\n";
						
						for my $dir ('N', 'E') {
							print "\n\n\t\t$dir Recap\n";
							print "\nNo Name                    Name                    |Flt|Rnk-A|Rnk-B|Rnk-C| Score | Pct  | Awards \n";
							foreach my $pid (sort bypid @sortedAllRanked) {
								if ($pid =~ /$dir/) { 
									my $pidcopy = $pid;
									(my $pd = $pidcopy) =~ s/^\w// ;
									my $plyr1   = $pairs{$pid}{'player1'};
									my $plyr2   = $pairs{$pid}{'player2'};
									my $flt     = $pairs{$pid}{'Flt'} ;
									my $score   = $pairs{$pid}{'Score'};
									my $Pct     = sprintf("%4.2f", 100*$pairs{$pid}{'Score'}/$maxScore );
									printf "%3s %-23s%-23s%4s", $pd, $plyr1, $plyr2, $flt ;
									foreach my $f (@stratlist) {
										$finish{$f} = (defined $allRanked{$pid}{$f} and $allRanked{$pid}{$f} ) ? $allRanked{$pid}{$f} : ' .' ;
									}
									if ($pid =~ /N/) {
										$Awd = defined $NSAwd{$pid} ? $NSAwd{$pid} : '';
										$Rsn = defined $NSRsn{$pid} ? "\(S$NSRsn{$pid}\)" : '';
									} else {
										$Awd = defined $EWAwd{$pid} ? $EWAwd{$pid} : '';
										$Rsn = defined $EWRsn{$pid} ? "\(S$EWRsn{$pid}\)" : '';
									}
									# print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}| $score   $Pct   $Awd$Rsn\n";
									if ($Awd) {
										printf " |  %2s |  %2s |  %2s | %6.2f| %5.2f|%5.2f%4s\n",$finish{'A'},$finish{'B'},$finish{'C'}, $score, $Pct, $Awd, $Rsn;
									} else {
										printf " |  %2s |  %2s |  %2s | %6.2f| %5.2f|\n",$finish{'A'},$finish{'B'},$finish{'C'}, $score, $Pct;
									}
								}
							}
							print "\n\n" ;
						}
					#}

				} # end individual NS and EW player loops for Mitchell movement


				else { # Howell - loop through all players, assign finish, rank and award plus reason

					# create list of A pids, B pids, C pids >>> @{$pids{$flt}}
					# create count of each list(?) %prcnt{$flt} 
					foreach my $pid (keys %pairs ) {
						$flt = $pairs{$pid}{'Flt'} ;
						$prcnt{'A'}++ ;
						$prcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
						$prcnt{'C'}++ if ($flt eq 'C') ;
						push (@{$pids{$flt}}, $pid) ; # pids is a hash of arrays
					}

				  # within each strat, sort list of pair_ids by score
					foreach my $flt (@stratlist) {
			      @{$sortedpids{$flt}} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pids{$flt}} ); # sort descending
					}

					# calculate the award list - 
					# If this is an open game (unlimited strat A), add paircnt from a restricted game if it exists
					# We will always assume open section is 'A', and any restricted section is 'B'.  
					# May need to rethink that assumption.
          if ($sectionname eq 'A') {
					  my $gmidB = $gameid =~ s/\w$/B/ ;
					  if (defined $nPlayers{$gmidB} ) { 
							if ($opt_d) {print "adding $nPlayers{$gmidB} tables from section $gmidB\n";}
					    $prcnt{'A'} = $prcnt{'A'} + $nPlayers{$gmidB}/2 ;
						}
					}
					$specialFactor = 1.0 ;
					$pprcnt = \%prcnt ;
					$pmplimits = \@mplimits;
					$pstratlist = \@stratlist;
					%myAwards = calcAwards($specialFactor, $pprcnt, $pstratlist, $pmplimits) ; # %myAwards{'A'}{1} = 1.4 e.g.

					my $ratio ;
					# sanity check for myAwards, compare TCG first place strat A award with the calculated first place strat A award 
					if ($pairs{${$sortedpids{'A'}}[0]}{'Award1'} != $myAwards{'A'}{1} ) {
            $ratio = $pairs{$sortedpids{'A'}[0]}{'Award1'} / $myAwards{'A'}{1} ;
						$ratio = sprintf("%5.2f", $ratio) ;
						$specialFactor = $ratio ; # might be a special game - diff award and depth of award
						# print "Mismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
						# print "Strat A 1st place is $sortedpids{'A'}[0] ? Their Award is $pairs{$sortedpids{'A'}[0]}{'Award1'} ?\n" ;
						# print "my calc for 1st place in strat A is $myAwards{'A'}{1} ?\n";
						# print "Is this a special game?  What now, genius?\n\n";
					} else { # matched !
						if ($opt_d) {
						  print "\tYour awards (for first place, anyway), match TCG.  Nice going ace.\n\n";
						}
					}

					# ?? here is where you can run calcAwards a second time with a new value for specialFactor
					if ($ratio != 1.0) {
						$specialFactor = $ratio ;
						%myAwards = calcAwards($specialFactor, $pprcnt, $pstratlist, $pmplimits) ; # %myAwards{'A'}{1} = 1.4 e.g.
            my $ratio = $pairs{$sortedpids{'A'}[0]}{'Award1'} / $myAwards{'A'}{1} ;
						$ratio = sprintf("%5.2f", $ratio) ;
						if ($ratio != 1.0) {
							$specialFactor = $ratio ; # must be a special game - diff award and depth of award
							# print "Mismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
							# print "Strat A 1st place is $sortedpids{'A'}[0] ? Their Award is $pairs{$sortedpids{'A'}[0]}{'Award1'} ?\n" ;
							# print "my calc for 1st place in strat A is $myAwards{'A'}{1} ?\n";
							# print "Is this a special game?  What now, genius?\n\n";
						} else { # matched !
							# if ($opt_d) {
								print "\tSecond chance - your awards (for first place, anyway), match TCG.  Nice going ace.\n\n";
							# }
						}
					}

					# assume 40% depth of award
					foreach my $flt (@stratlist) { 
						$depth{$flt} = sprintf("%2.0f", 0.4 * $prcnt{$flt} );
						# if ( $specialFactor ) { # special game; modify top flight only; weird online game rule
						# 	if ($prcnt{'A'} >= 10 )                     { $depth{'A'} = 6; next ;}
						# 	if ($prcnt{'A'} >= 7 and $prcnt{'A'} <= 9 ) { $depth{'A'} = 5; next ;}
						# 	if ($prcnt{'A'} == 5 or $prcnt{'A'} == 6 )  { $depth{'A'} = 4; next ;}
						# 	if ($prcnt{'A'} == 4 )                      { $depth{'A'} = 3; next ;}
						# 	if ($prcnt{'A'} == 3 )                      { $depth{'A'} = 2; }
						# }
						if   ($prcnt{'C'} == 3 )                      { $depth{'C'} = 2; } # an apparent exception to 40% rule
						for my $finish (1..$depth{$flt}) {
							push (@{$Places{$flt}}, $finish); # create a list @Places{'A'}=[1,2,3,4,5] e.g.
						}
					}

					if ($opt_d) {
						print "\n\tDepth of Award\n";
						print "\t A\t B\t C\n";
						print "\t$depth{'A'}\t$depth{'B'}\t$depth{'C'}\t\n";
					}

					$pPlaces  = \%Places  ;
				  # rank pair_ids by flt, by score: $allRanked{$pid}{$flt} = $rankstring [2 or 3/4 or 1/3]
					$psortedpids = \%sortedpids;
					$ppairs = \%pairs ;
				  %allRanked = rankPairs  ($pPlaces, $pstratlist, $psortedpids, $ppairs) ;

					@sortedAllRanked = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } keys %allRanked ;


					$pmyAwards  = \%myAwards  ;
					$pallRanked = \%allRanked ;
					($pPts, $pRank, $pAwd, $pRsn) = rankAwardReason ($pallRanked, $psortedpids, $ppairs, $pstratlist, $pPlaces, $pmyAwards ) ;

					%Pts  = %{$pPts} ;
					%Rank = %{$pRank} ;
					%Awd  = %{$pAwd} ;
					%Rsn  = %{$pRsn} ;

					# if ($opt_d) {
						print "\n\t\tWinners list\n";
						print "\n\n# Place pid \tscr \tFlt \tRnk1 \tRnk2 \tRnk3\tAwdA\tAwdB\tAwdC\tAward(Rsn)\n" ;
						my $place = 0 ;
						foreach my $pid (@sortedAllRanked) {
							$place++ ;
							my $score   = $pairs{$pid}{'Score'};
							my $flt     = $pairs{$pid}{'Flt'} ;
							print "#  $place   $pid \t$score \t$flt ";
							foreach my $f (@stratlist) {
								$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '     ' ;
								$Pts{$f} = defined $Pts{$pid}{$f} ? $Pts{$pid}{$f} : '      ' ;
							}
							$Awd = defined $Awd{$pid} ? $Awd{$pid} : '';
							$Rsn = defined $Rsn{$pid} ? "\(S$Rsn{$pid}\)" : '';
							print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}\t$Pts{'A'}\t$Pts{'B'}\t$Pts{'C'}\t$Awd$Rsn\n";
						}

						my $bdsPlayed ;
						foreach my $bnum (sort {$a <=> $b} keys %hd) {
							if ( defined $hd{$bnum}{'results'} ) {
								$bdsPlayed++;
							}
						}
						my $maxScore  = $bdsPlayed*$event{'top'} ;
						print "bdsPlayed=$bdsPlayed; maxScore=$maxScore\n";
						print "\n\n\t\tRecap\n";
						print "\nNo Name                    Name                    |Flt|Rnk-A|Rnk-B|Rnk-C| Score | Pct | Awards \n";
						foreach my $pid (sort bypid @sortedAllRanked) {
							my $pidcopy = $pid;
							(my $pd = $pidcopy) =~ s/^\w// ;
							my $plyr1   = $pairs{$pid}{'player1'};
							my $plyr2   = $pairs{$pid}{'player2'};
							my $flt     = $pairs{$pid}{'Flt'} ;
							my $score   = $pairs{$pid}{'Score'};
							my $Pct     = sprintf("%4.2f", 100*$pairs{$pid}{'Score'}/$maxScore );
							printf "%3s %-23s%-23s%4s", $pd, $plyr1, $plyr2, $flt ;
							foreach my $f (@stratlist) {
								$finish{$f} = (defined $allRanked{$pid}{$f} and $allRanked{$pid}{$f} ) ? $allRanked{$pid}{$f} : '. ' ;
							}
							$Awd = defined $Awd{$pid} ? $Awd{$pid} : '';
							$Rsn = defined $Rsn{$pid} ? "\(S$Rsn{$pid}\)" : '';
							print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}| $score   $Pct   $Awd$Rsn\n";
						}
					#}

					# debug below for OneWinner games only ...
					if ($opt_d) {
					 	print "No Name                   Name                   |Flt|Rnk-A|Rnk-B|Rnk-C| Score | Pct | Awards   |\n";
					 	print "------------------------------------------------- --- ----- ----- ----- ------- ----- ----------\n";
					 	foreach my $pid (sort bypid keys %pairs) {
					 		my ($plr1, $plr2, $flt, $rA, $rB, $rC, $scr, $pct, $awd, $rsn);
					 		$plr1 = $pairs{$pid}{'player1'} ;
					 		$plr2 = $pairs{$pid}{'player2'} ;
					    $flt = $pairs{$pid}{'Flt'} ; 
					    $rA = $pairs{$pid}{'Rnk1S'} ne '' ? $pairs{$pid}{'Rnk1S'} : '.'; 
					    $rB = $pairs{$pid}{'Rnk2S'} ne '' ? $pairs{$pid}{'Rnk2S'} : '.'; 
					    $rC = $pairs{$pid}{'Rnk3S'} ne '' ? $pairs{$pid}{'Rnk3S'} : '.'; 
					    $scr = $pairs{$pid}{'Score'} ; 
					    $pct = $pairs{$pid}{'Pct'} ; 
					    $awd = $pairs{$pid}{'Award1'} ; 
					 		$rsn = (defined $awd and $awd ne '') ? '(' . "$pairs{$pid}{'reason'}" . ')' :'' ;
					 		print "$pid  $plr1\t$plr2\t\t$flt  $rA\t$rB\t$rC\t\|  $scr $pct  $awd$rsn\n";
					 		print "\t\t\t\tCompared to calcAwards\n";
							foreach my $f (@stratlist) {
								$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '. ' ;
							}
					 		# find highest value of 3 possible myawards
							# $awd = "$myAwards{'A'}{$rA} ? $myAwards{'B'}{$rB} ? $myAwards{'C'}{$rC}";
							$Awd = defined $Awd{$pid} ? $Awd{$pid} : '';
							$Rsn = defined $Rsn{$pid} ? "\(S$Rsn{$pid}\)" : '';
					 		print "$pid  $plr1\t$plr2\t\t$flt  $finish{'A'}\t$finish{'B'}\t$finish{'C'}\t\|  $scr $pct  $Awd$Rsn\n\n";
					 	}
					}

				} # section loop
			} # processing winnersPlayersBlock

				# If doing overall ranking of a combined section game in which all sections 
				# are ranked togehter, do that first, assigning (1st, 2nd, 3rd...)
				# values down to the "depth of award".
				# If ranking 2 sections where one section is restricted, then all those tables are combined with the open tables
				# of the open section thus increasing its table count, for purposes of the open strat ONLY.
				# If only 1 section, if Mitchell, do each section separately, NS then EW
				# section ranking.  
				# If OneWinner, rank all pairs in the section.
				#
				# Display ranking only to the 'depth of award', which is 40% of the
				# number of pairs in the comparison group, rounded to the nearest
				# whole number with .5 rounded up.  For overall awards, a half table is
				# counted as a full table.
				# my $paircnt = 0+(keys %pairs);
				# if ($isMitchell) { # advantage of BBO is there is never a sitout. always same number of EW & NS pairs.
				# 	my ($NSpids) = (keys %pairs) =~ /N/g ;
				# 	my $pair_id_list = join ',',(keys %pairs);
				#  my $NSpaircnt = $pair_id_list =~ s/(\w\d+)N/$1N/ ;
				#  my $EWpaircnt = $pair_id_list =~ s/(\w\d+)E/$1E/ ;
				# 	my $tablecnt  = $NWpaircnt >= $EWpaircnt ? $NWpaircnt : $EWpaircnt;
				# 	my $depthOfAward = sprintf("%3.0f", 0.4 * $tablecnt);
				#	foreach my $pr (
				# }
				# if ($hasOveralls) {
				# @pids = sort {$pairs{$b}{'Score'} <=> $pairs{$a}{'Score'}} keys %pairs ; # sort all descending
				# }

			# Output the modified winnersPlayersBlock
			# Split Block into an array of lines
			# Read each line, reassigning ranking and award 'reason', including winner's list
			my @arrayOfLines = split "\n", $winnersPlayersBlock ;
			foreach my $ln (@arrayOfLines) {
				# winners list may have two players per line
				(my ($player1, $player2, $pct ) = $ln) =~ 
					/<tr> <td><span.*?;">([\w\s]+)<\/span> - <span.*?;">([\w\s]+)<\/span><\/td> <td class="right">([\d\.]+\s*)<\/td>/g;
				if (defined $pct) {
					$pct =~ s/\s+$//g ; # strip trailing space
					my $newpct = sprintf ("%5.2f", $pct); # ensure 5 characters: e.g. 56.70 instead of 56.7
					$ln =~ s/$pct<\/td>/$newpct<\/td>/ ;
				}

				# find $player1, assign their rank and flt
				foreach my $prid (keys %pairs) {
					if ($pairs{$prid}{'player1'} eq $player1) {
						my $flt = $pairs{$prid}{'Flt'}; 
						my $rnk1s = $pairs{$prid}{'Rnk1S'};
						my $rnk2s = $pairs{$prid}{'Rnk1S'};
						my $rnk3s = $pairs{$prid}{'Rnk1S'};
						$ln =~ s/ Y/ $pairs{$prid}{'flt'}/ ;
					}
				}
        print ACBLRESULTS "$ln\n"; 
      }
		} # end of processing all lines between "Winners List" and "/pre"
		########################################################################################################
 

		# save the board number for the invokeLeadsolver call
		if (/class="boardnum">(\d+)<\/td>/ ) {
			$bnum = $1;
		}

		##################################  Add Lead Analysis to the OL  #######################################
		#
		# substitute each line of results:
		#  N-S   E-W    N-S    E-W   Contract Lead  Click on Match for BBO Instant Replay
		#  150          4.50   2.50   2N W -2  %spades;T  1-Van Deusen-Peterson vs 2-Cull-Bending
		#                                      ^^^^^^^^^
		# with a replacement line where the OL is surrounded by HTML onmouseover func
		#
		# <span onmouseover="tooltip.show(0,'','...');" onmouseout="tooltip.hide();">&spades;T</span>  1-Van
		#                                                                            ^^^^^^^^^
		# where basic ... is provided by invokeLeadsolver subr, then augmented with HTML code
		#
		# This assumes we know the hand for these results.  If we're gathering the
		# hands as go, this could be a near thing.  Nah.
		#
		########################################################################################################

		if (/Instant Replay/i ... /<\/pre>/ ) { # beginning of consecutive lines of deal results
			chomp;
			my $result = $_ ; # save $_ since it gets smushed quickly

		  if ($result =~ /Instant Replay/i ) { 
        print ACBLRESULTS "$result\n"; # pass header line thru
				next;
      }

		  if ($result =~ /PASS\/O/i ) { 
				$result =~ s/PASS\/O  /PASS\/O/ ; # trim 2 spaces
        print ACBLRESULTS "$result\n"; # pass PASS/O thru since no declr madedown or OL
				next;
			}

			if ($result =~ /^\s*$/) { # don't process blank line
        print ACBLRESULTS "$result\n"; 
			  next ;
      }

			if ($result =~ /<\/pre>/ ) {
				%LeadAnalysis = (); # done analyzing this bnum, reinitialize
				$prestr = '';       # reinitialize
				$prevAnalysis = ''; # reinitialize
        print ACBLRESULTS "$result\n"; # </pre>
				next ;
			}

			my ($ContractLevel, $ContractDenom, $declr, $madeDown, $leadSuit, $leadCard) ; 
			$madeDown = '  ';
			# fracture the result line
			my $scores = substr($result,0,29); # includes 2 spaces after EW mtchpts
			my $rol = substr($result,29) ; # everything after scores = remainder of line
			my ($ContractOL) = $rol =~ /(.*?)<a href=.*/ ;
      my ($handviewer) = $rol =~ /(<a href.*)$/ ;

			# search $ContractOL for 'A==', 'A++', 'A+= -6', 'A+- -6', 'A-+ -6' and maybe 'A=+', 'A=-', 'A-='
			# In any event, all start with 'A', so easy to detect.
			if ($ContractOL =~ /A[=+-]+/ ) { 
			  my $line = $scores . $ContractOL . ' ' . $handviewer ; # add a space
				print ACBLRESULTS "$line\n";
				next; # avoid printing the original line
			}

			($ContractLevel, $ContractDenom, $declr, $madeDown, $leadSuit, $leadCard) = 
			  $ContractOL =~ /(\d)(\D+) ([NESW]) (-?\+?\d?\s+) (\D+)(\w)/ ;

			##########################################################################################
			#################  incredibly, it is possible to have no opening lead in #################
			#                  a BBO game.  When that happens, skip the lead analysis
			#                  and print the line.
			##########################################################################################
			##########################################################################################
			if (not defined $leadSuit or not defined $leadCard) {
        print ACBLRESULTS "$result\n"; 
			  next ;
			}

      # N.B. $madeDown could be all spaces (when contract makes exactly)
			$madeDown =~ s/\s// ; # trim 1 space

			if ($ContractDenom =~ /XX/ ) {
			  $madeDown =~ s/\s\s//; # trim 2 spaces
      } elsif ($ContractDenom =~ /X/ ) {
			  $madeDown =~ s/\s//; # trim 1 space
			}

			my $htmlOL = $leadSuit . $leadCard ;

      my ($ContractSuit) = $ContractDenom =~ /&clubs;/ ? 'C' :
			                       $ContractDenom =~ /&diams;/ ? 'D' :
			                         $ContractDenom =~ /&hearts;/ ? 'H' :
			                           $ContractDenom =~ /&spades;/ ? 'S' : 
			                             $ContractDenom =~ 'N' ? 'N' : '?';
			my $Contract = $ContractLevel . $ContractSuit ;

      my ($OLSuit) = $leadSuit =~ /&clubs;/ ? 'C' :
			                 $leadSuit =~ /&diams;/ ? 'D' :
			                   $leadSuit =~ /&hearts;/ ? 'H' :
			                     $leadSuit =~ /&spades;/ ? 'S' : '?';

			# picking out the OL is tricky.  The right end is easily identified by
			# its border against "<a href=" but the left side can be 2, 3 or more
			# spaces following the "contract declr madeDown"

		  $phd = \%hd ;
      my $pdeal = $phd->{$bnum}; # ptr to this slice of deal hash 
			my %deal = %$pdeal;
			# my $nhand = $deal{'north'};

			#if ($opt_d) {
				# print "$rol\n$ContractOL\n";
				#  print "\tbnum: $bnum contract: $Contract $madeDown declr: $declr OL: $OLSuit$leadCard\n";
				#}

			if (!$LeadAnalysis{$ContractSuit.$declr} ) { # do analysis only if you haven't done it before
        my $pleadcardTricks = invokeLeadsolver($bnum, $pdeal, $declr, $Contract);
			  # returns hash where keys = leader's (unique) cards, 
				#                  values = num def tricks possible 
				# e.g., %$pleadcardTricks{'SQ'}=6 means the lead of the SQ should
				# result in 6 def tricks for the Contract denom (regardless of level)
				# for this declr for this hand
				warn " pleadcardTricks returned blank" if !$pleadcardTricks ;
		    our %leadcardTricks = %$pleadcardTricks ; # make global for sort sub

				# Before sorting the hash by most tricks/suit, add back the cards that
				# LeadSolver ignores because they are the lower of 2 or more
				# consecutive suit cards.  Like S987, where only the 9 is analyzed.
				#
		    # Add lower consecutive cards in each suit from leader's hand; those
		    # card(s) will be missing from the %leadcardTricks hash keys.  Add the
		    # missing card(s) to the hash keys with a value the same as the
		    # equivalent higher ranking card.
		    # E.g. AK - only A is evaluated, so add K with same trickvalue as A
		    my $leader = $declr eq 'N' ? 'east' : 
	             	       $declr eq 'E' ? 'south' : 
					     	         $declr eq 'S' ? 'west' : 
					  	   	         $declr eq 'W' ? 'north' : '?' ;
  
		    my $prevcardhex = 0; # find consec cards

		    my $suitindx = 0; # 0=sp, 1=hrts, 2=dia, 3=clb
		    my @suitlist = ('S', 'H', 'D', 'C');
		    my ($card, $prev);
		    foreach my $suit (split/\./, $deal{$leader}) {
			    foreach my $suitcard (split //, $suit) {
				    $suitcard =~ tr/TJQKA/ABCDE/; # convert card to hex char
				    my $suitcardhex = hex($suitcard); # change char to hex number

				    if ($suitcardhex == $prevcardhex-1) {
				     $card = sprintf "%X", $suitcardhex;
				     $prev = sprintf "%X", $prevcardhex;
				     $card =~ tr/ABCDE/TJQKA/; # convert back to char
				     $prev =~ tr/ABCDE/TJQKA/;
				     my $suitabbrev = $suitlist[$suitindx] ;
				     my $newcard  = $suitabbrev . $card;
				     my $prevcard = $suitabbrev . $prev;
				     $leadcardTricks{$newcard} = $leadcardTricks{$prevcard};
				    }
				    $prevcardhex = $suitcardhex ;
			    } # card in suit loop
			    $suitindx++; # examine next suit
			    $prevcardhex = 0 ; # start over for each suit
		    } # suit loop, not fruitloop

				# NOW we can finally build the "pre-string" for the OL
		    $prestr = '<span onmouseover="tooltip.show(0,\'\',\'' ;
		    my $iteration = 0; # clumsy way to identify first pass thru loop
		    my $prevsuit = 'S'; # always start with spades, unless void
		    my $prevtrickcount = 0; # when trickcount decreases, add <br>-----<br> divider

		    foreach my $suitcard (sort bytrickcountbysuitbycard keys %leadcardTricks) {
			    my ($suit, $card) = $suitcard =~ /(\w)(\w)/;
			    my $trickcount    = $leadcardTricks{$suitcard};
  
			    if ($iteration == 0 ) { # first pass is special case
				    $iteration++ ;
				    $prestr .= "$trickcount def tricks<br>after leading" ;
				    $prestr .= htmlsuit($suit) ;
				    $prevsuit = $suit; # avoid adding the html &suit designator for each card of the suit
			    }

			    # trickcount decrease?
			    if ($trickcount < $prevtrickcount) {
		  	    $prestr .= "<br>-----<br>$trickcount def tricks<br>after leading" ; 
				    $prevsuit = ''; # reset the suit too
    	    }
			    $prevtrickcount = $trickcount ;

			    # new suit?
			    if ($suit ne $prevsuit) { # add new html &suit designator
				    $prestr .= htmlsuit($suit) ;
			    }
			    $prevsuit = $suit ;

			    $prestr .= $card ;
		    } # end of LeadCard loop
		    $prestr .= '<br>\');" onmouseout="tooltip.hide();">' ; # end of addon
				$LeadAnalysis{$ContractSuit.$declr} = $prestr; # save 
	    } else {
		    $prestr = $LeadAnalysis{$ContractSuit.$declr} ;
	    }

		  my $newline = $scores . $ContractLevel . "$ContractDenom $declr $madeDown  " . 
		    $prestr . $htmlOL . '</span>' . $handviewer;
		  print ACBLRESULTS "$newline\n";
		  next ; # suppress printing the orig line 
	  }

		if (/<\/body>/) { # at the end of the file
			$phd = \%hd ;
			$HCPdata = buildHCPdataString($phd);
			print ACBLRESULTS '<script language="JavaScript" type="text/javascript">',"\n";
			print ACBLRESULTS '<!--', "\n";
			print ACBLRESULTS "function HCPdata\(\) \{\n" ;
			print ACBLRESULTS "  HCP =\n" ;
			print ACBLRESULTS "[";
			print ACBLRESULTS "$HCPdata"; # produced after reading PBN file
			print ACBLRESULTS "];\n";
			print ACBLRESULTS <<"DONE";
  return HCP; // N,S,E,W
\}
-->
<\/script>
DONE
		}


		####################################################################################
		#
		# All surviving lines are passed thru. Most modified and inserted lines don't
		# get to this point because of a 'next;' statement.  So unmodified lines
		# should get here and be passed thru.
		# Replacements and insertions must be done ABOVE, because the original line is 
		# passed thru BELOW.
		#
		####################################################################################
		



		print ACBLRESULTS ; # glean info for the anonymous json hash





	  # EVENT db columns
	  # GameId, 	club, 		datestr, event, 	scoring, session, 
	  # gametype, rating, 	section, movement, rounds, 
	  # director, nstrats, strats,   max_mp1, 	max_mp2, 
	  # max_mp3, 	top, 			clubnum, sanction

		if ( /EVENT[>&gt;]*\s+([-:#\w\s]+)\s*\|/ ) {
			$event{'event'} = $1;
			$event{'event'} =~ s/\s*$//; # trim trailing spaces
			$event{'event'} =~ s/^\s*//; # trim leading spaces
			my @eventSession = split / /,$event{'event'} ; #6218 Mid-Valley Open Thurs 3:00
	    $event{'session'} = shift @eventSession ; #6138
			# $event{'event'} = join ' ', @eventSession ;
			$event{'event'} =~ s/\s*$//; # trim trailing spaces
			next ;
		}

	  if ( /DATE[>&gt;]*\s+\w+?day, (.*?) \|CLUB NO\.[>&gt;]*\s*(\d+)\s+?\|/ ) {
	    $event{'datestr'} = $1;
	    $event{'clubnum'} = $2;
			next ;
	  }

		if ( /MP LIMITS[>&gt;]*\s+(\w+)\/?(\d*)\/?(\d*)\s+\|(.*)$/ ) {
			$event{'mplimits'}[0] = $1 ;
			$event{'mplimits'}[1] = $2 if (defined $2 && $2 ne '');
			$event{'mplimits'}[2] = $3 if (defined $3 && $3 ne '');
			$event{'club'}    = $4 ;
		  $event{'rating'}  = $event{'mplimits'}[0] =~ /None/i ? 'Club Masterpoint (100%, 80%, 80% Open)'
		                                                       : 'Club Masterpoint (80%, 60%, 40% 299er)';
		  if ( exists $event{'mplimits'}[2] ) {
		    $event{'nstrats'} = 3 ;
		    $event{'strats'} = 'ABC' ;
			  # } elsif ( exists $event{'mplimits'}[1] && $event{'mplimits'}[1] ne '' ) {
		  } elsif ( exists $event{'mplimits'}[1] ) {
		    $event{'nstrats'} = 2 ;
		    $event{'strats'} = 'AB' ;
		  } else {
		    $event{'nstrats'} = 1 ;
		    $event{'strats'} = 'A' ;
		  }
			next ;
		}

	  if ( /var top=(\d+)/ ) { # DANGER this matches multiple times; lucky the right one is the last one
			$event{'top'} = $1 ;
			next ;
	  }
	  if ( /var times_played=\[(\d+)/g ) { # save last match in case not all boards played same number of times
			$event{'rounds'} = $1 ;
			next ;
	  }
		
		# from func pairdata()
		# PLAYER names always assume section A, but we must sometimes add section
		# B when two separate BBO games for the same club are run at the same
		# time.  This happened occasionally on Mon eve when NewDeal club held an
		# open section and the Corvallis club held a 99er game at the same time.
		# ACBL allowed the games to appear as two sections, awarding more points
		# to both.  Change A->B when we do that, and enter both htm files together
		# on the command line, open (section A) file first.
		#
		# "A8E","Michael Green","Randy Naef","A8N","...   =  Mitchell
		# "A6NS","Kirk Forkner","Jeanne Krier" = why does Howell need NS?? if Howell, don't need N or E & certainly not 'NS'!
		#    ... that is how TCG does it.
		#
		# test first entry - if 'E', then Mitchell; otherwise remove 'NS'
	  if (/\s+p = \[(.*?)];/ ) { # pair enclosure
			chomp; # remove EOL
			$pairsstr = $1;
			my @array = $pairsstr =~ /"(A\d+\w*)","(.*?)","(.*?)",?/g;
			if ($array[0] =~ /NS/) { $isHowell++};  # have only NS players; excise 'NS' later
			
			# manipulate pairids to match ACBLmerge and expectations of UpdateDB
			for ($i=0; $i<scalar(@array); $i=$i+3) {
			  if ($array[$i] =~ /E/) {  # have EW players
					$isMitchell++ ;
					$isHowell = 0 ;
					$array[$i] =~ s/NS$/N/ ; # change 'NS' 'A9NS'->'A9N'
					$array[$i] =~ s/EW$/E/ ; # change 'EW' 'A9EW'->'A9E'
	      };
				$array[$i] =~ s/A/B/ if $sectionname eq 'B'; # hosed if ever more than two sections!!
				if ($isHowell) {
					$array[$i] =~ s/NS$// ; # excise 'NS' 'A9NS'->'A9'
					$array[$i] =~ s/EW$// ; # excise 'EW' 'A9EW'->'A9' - this should never happen!
	      }
			  $pairs{$array[$i]}{'player1'} = $array[$i+1]; 
			  $pairs{$array[$i]}{'player2'} = $array[$i+2];
      }
			# debug
			# print "isHowell=$isHowell   isMitchell=$isMitchell\n";
			# $pairs{$1}{'player1'} = $pairsstr =~ /"(A\d+\w?)","(.*?)",/g;
			# $pairs{$1}{'player2'} = $pairsstr =~ /"(A\d+\w?)",".*?","(.*?)",/g;
			next ;
		}

		# Acquire board number
		if (/<td class="boardnum">(\d+)/) {
			$bnum = $1 ;
			# print "\nbd $bnum: ";
		}

		my $isNewDeal = 0;
		# HAND RECORD (optional '-p')
		if ($opt_p) { # gather the hand info only if creating a PBN file
			if (/<td class="boardnum">\d+/ ... /<table class="hcp_makeable"><tr>/) { # deal enclosure
			  s/-<br>/<br>/; # remove '-' = void suit, but not the - in N-S

				if (/<td class="(north)">/ or 
				  	/<td class="(east)">/ or 
						/<td class="(south)">/ or 
				  	/<td class="(west)">/ ) {
		      $dir = $1 ;
					# print "\n\t$dir:";
					if ($dir eq 'east') { # insert table markers if 'east'
						# print this line, add 2 more
						# print ACBLRESULTS;
			      print ACBLRESULTS "      <div class=\"eastwrapper\">\n" ;
			      print ACBLRESULTS "      <div class=\"tablecloth\"></div>\n" ;

		        my $dlr ; # North, East, South, West
		        my $vul ; # None, N-S, E-W, Both
		        ($dlr, $vul) = dealerVul($bnum);

				    # insert Vul lines as appropriate
			      if ($vul eq 'NS' or $vul eq 'Both') {
			        print ACBLRESULTS "      <div class=\"Nvul\"></div>\n" ;
			        print ACBLRESULTS "      <div class=\"Svul\"></div>\n" ;
	          }
			      if ($vul eq 'EW' or $vul eq 'Both') {
			        print ACBLRESULTS "      <div class=\"Evul\"></div>\n" ;
			        print ACBLRESULTS "      <div class=\"Wvul\"></div>\n" ;
            }
				    next; # avoid duplicating <td class="east">
					}
				}

				if (/&(spades);(\w*)<br>/  or
					  /&(hearts);<\/span>(\w*)<br>/ or
					  /&(diams);<\/span>(\w*)<br>/ or
						/&(clubs);(\w*)<br>/ ) {
				  $suit = $1 ;
				  $cards = defined $2 ? $2 : '' ;
				  $thisDeal{$bnum}{$dir}{$suit} = $cards;
					# print "$suit: $cards ";
					# print "\n" if $dir eq 'south' and $suit eq 'clubs';
					if ($dir eq 'east' and $suit eq 'clubs') {
						# print ACBLRESULTS;
						print ACBLRESULTS "      </div>\n" ; # eastwrapper
				    next; # avoid duplicating &clubs twice
					}
				}

				if (/<table class="hcp_makeable">/) { 
          # done filling $thisDeal{$bnum}{[dir]}{[suit]}
				  # if this is a new deal, not already existing in the PBN, add it to
				  # the PBN file below.  Set a flag here that this is a new deal.
				  # Determine whether this is a new deal by testing for the
				  # existence of the $hd{$bnum} hash.
				  if (not defined $hd{$bnum}{'west'} ) {
					  $isNewDeal++;
				  }
					my ($dlr, $vul) = dealerVul($bnum);
					my $west =
              $thisDeal{$bnum}{'west'}{'spades'} . '.' .
							$thisDeal{$bnum}{'west'}{'hearts'} . '.' .
							$thisDeal{$bnum}{'west'}{'diams'}  . '.' .
							$thisDeal{$bnum}{'west'}{'clubs'};
					my $north = 
              $thisDeal{$bnum}{'north'}{'spades'} . '.' .
							$thisDeal{$bnum}{'north'}{'hearts'} . '.' .
							$thisDeal{$bnum}{'north'}{'diams'}  . '.' .
							$thisDeal{$bnum}{'north'}{'clubs'};
					my $east =
              $thisDeal{$bnum}{'east'}{'spades'} . '.' .
							$thisDeal{$bnum}{'east'}{'hearts'} . '.' .
							$thisDeal{$bnum}{'east'}{'diams'}  . '.' .
							$thisDeal{$bnum}{'east'}{'clubs'};
					my $south =
              $thisDeal{$bnum}{'south'}{'spades'} . '.' .
							$thisDeal{$bnum}{'south'}{'hearts'} . '.' .
							$thisDeal{$bnum}{'south'}{'diams'}  . '.' .
							$thisDeal{$bnum}{'south'}{'clubs'};

				  # create 'dir' hashes as a string composed of ALL suits separated 
					# by '.', hands separated by ' '
				  $thisDeal{$bnum}{'west'}  = $west ;
				  $thisDeal{$bnum}{'north'} = $north ;
				  $thisDeal{$bnum}{'east'}  = $east ;
				  $thisDeal{$bnum}{'south'} = $south ;

					# very slow calculation of 'gibdd' hash for this bd
					my $pTHIShd = \%thisDeal;
				  # avoid calling DDsolver when you are making the second pass for section B
					# using the same hands, by checking for the existence of $hd{$bnum}{'gibdd'}
					if (not defined $hd{$bnum}{'gibdd'}) {
				    $pTHIShd = invokeDDsolver($pTHIShd);
						if ( $opt_d ) {
			        print "Just Created 'gibdd' for hand $bnum gibdd = $thisDeal{$bnum}{'gibdd'} etc\n";
						}
					}

					# write this deal to the PBN if it is a new deal
					if ($isNewDeal) {
						my @denoms = ('NT', 'S', 'H', 'D', 'C');
						my @seats  = ('E', 'S', 'W', 'N');
						my $site = $event{'club'} . " on BBO via TCG";
						my @fd = split /[\s,]+/, $event{'datestr'};
            my $YYYYMMDD = sprintf '%04d.%02d.%02d', $fd[2], monthNum($fd[0]), $fd[1];

					  print PBN "\[Event \"$event{'event'}\"]\n";
					  print PBN "\[Site \"$site\"]\n";
					  print PBN "\[Date \"$YYYYMMDD\"]\n";
					  print PBN "\[Board \"$bnum\"]\n";
					  print PBN "\[Dealer \"$dlr\"]\n";
					  print PBN "\[Vulnerable \"$vul\"]\n";
					  print PBN "\[Deal \"W:$west $north $east $south\"]\n";
					  print PBN "\[Scoring \"##MP\"]\n" if $bnum == 1 ;

            # Include double dummy results
						# my $dd = $hd{$hnum}{'dd'};
						my $dd = $thisDeal{$bnum}{'gibdd'};
            if (defined $dd && $dd !~ /-/) {
              print PBN '[OptimumResultTable "Declarer;Denomination\2R;Result\2R"]', "\n";
              for my $denom (0..4) {
                for my $seat (0..3) {
                  $ntricks = hex substr($dd, $denom*4 + $seat, 1);
                  if ($seat == 0 || $seat == 2) { $ntricks = 13 - $ntricks; }
                  printf PBN "%s %2s %2d\n", $seats[$seat], $denoms[$denom], $ntricks;
                }
              }
            }
						print PBN "\n"; # blank line separates each deal

						# before leaving this loop, add $thisDeal{$bnum} to %hd
						$hd{$bnum} = $thisDeal{$bnum} ;
						%thisDeal = ();
						# print "keys of \%hd after trying to add \%thisDeal\{$bnum}: ",
						#    join ",",(sort numerically keys %hd), "\n";
				  }
        }
		  }
		} else { # else if not adding to a PBN, just insert table markers 
		  if ( /<td class="east"/ .. /^&clubs;/ ) {
		    if ( /<td class="east"/ ) {
		  		# print this line, add 2 more
		  	  print ACBLRESULTS "      <div class=\"eastwrapper\">\n" ;
		  	  print ACBLRESULTS "      <div class=\"tablecloth\"></div>\n" ;

		      my $dlr ; # North, East, South, West
		      my $vul ; # None, NS, EW, Both
		      ($dlr, $vul) = dealerVul($bnum);

		  		# insert Vul lines as appropriate
		  	  if ($vul eq 'NS' or $vul eq 'Both') {
		  	    print ACBLRESULTS "      <div class=\"Nvul\"></div>\n" ;
		  	    print ACBLRESULTS "      <div class=\"Svul\"></div>\n" ;
		      }
		  	  if ($vul eq 'EW' or $vul eq 'Both') {
		  	    print ACBLRESULTS "      <div class=\"Evul\"></div>\n" ;
		  	    print ACBLRESULTS "      <div class=\"Wvul\"></div>\n" ;
		      }
		  		next;
		    }
		  	if ( /^&clubs;/ ) {
		  		print ACBLRESULTS "      </div>\n" ; # eastwrapper
		  		next;
		  	}
		  }
		}

		# RESULTS info from boarddata()
		# this is what 'UpdateDB.pl' is expecting to read from the 'results' hash array in a json file:
	  #  0    1   2   3   4  5   6  7   8   9  10   11 
	  #nscor mpn mpe ns  ew lvl dn dcl res etf rnd  OL
	  #[-100,1.5,3.5,"2","5",5,"N","N",-2, 0,  "1","H3"],
		# TCG Results - no 'round' (because Barometer) & no ETF; calc & add??
	  if (/\s+var b=\[$/ ...  /^];/ ) { # deal enclosure
			if ( /var/ ) {
				$bd_cntr = 0 ;
				next;
			}
			next if ( /^];/ ) ;
			chomp; # remove EOL
			s/\[//; # remove '['
			s/]//; # remove ']'
			s/"AVE","AVE"/"AVE"/g; # remove redunant "AVE"
			s/"AVE\+","AVE-"/"AVE\+"/g; # remove redunant "AVE+-"
			s/"AVE-","AVE\+"/"AVE-"/g; # remove redunant "AVE+-"
			s/"//g; # remove all "
			my $bdresultstr = $_ ; # 6 elements per match for each board played: 50,5.00,"A1","A1","2S E -1","C4"
			                       #                                          nscor, mpn, NS,  EW, lvl+denom 
													   #															                                   dcl res ,OL
			# if (/AVE/) { print "$_\n"; }
			$bd_cntr++;
			@boarddata = split /,/, $bdresultstr ; # array of array contains 6 x $times_played per board
			# print join ',', @boarddata,"\n";
			# expand the contract/declarer/result - (address case AVE)
			my $nelements = 0+ @boarddata;
			# break the long array @boarddata into 10 element arrays indexed by timePlayed: %hd{$bd}{'results'}[timePlayed][element]
			# if ($opt_d) {
			# 	print "Bd:$bd_cntr";
			# }
			for ($i=0; $i<$nelements; $i=$i+6) {
				my $timePlayed = $i/6 ;
				# print " - - i=$i timePlayed $timePlayed nelements=$nelements\n";
				# add nscor, "ns", "ew", "OL"
				if ($boarddata[$i] =~ /\d+/ ) {
			    $hd{$bd_cntr}{'results'}[$timePlayed][0]  = 0 + $boarddata[$i] ; # nscor
        } else {
			    $hd{$bd_cntr}{'results'}[$timePlayed][0]  = $boarddata[$i] ; # non-numeric nscor
				}

				# ACBLmerge does not prepend the section (always 'A' in BBO games) in the pairid in the results, 
				# whereas TCG does so, but omits the direction!.  (ACBLmerge) 1N <=> (TCG) A1 and 3E <=> A3
				# In this regard, ACBLmerge is inconsistent, since, in the %pairs hash, the pairids 
				# always prepend the section, as does TCG. (Both use A1N & A3E)
				# The problem is that UpdateDB.pl prepends the section to the pairid in the results 
				# hash elements 3 & 4 (ns & ew).  So 1N -> A1N & 3E -> A3E to suit ACBLmerge.  However, this 
				# adds a redundant section designator for TCG results!
				# Therefore, here, I must remove the leading section 'A' in 
				# %hd{'bnum'}{'results'}[3,4] entries to keep UpdateDB happy
				# But I must append 'N' & 'E' to TCG data when isMitchell to match expectations of ACBLmerge & UpdateDB
				$boarddata[$i+2] =~ s/^A// ; # excise section 'A' from nspairid 'A2'->'2'
				$boarddata[$i+3] =~ s/^A// ; # excise section 'A' from ewpairid 'A2'->'2'
				if ($isMitchell) { # further massaging to add direction if Mitchell
					$boarddata[$i+2] .= 'N' ; # append 'N' to nspairid '2'->'2N'
					$boarddata[$i+3] .= 'E' ; # append 'E' to ewpairid '1'->'1E'
	      }
				if ($isHowell) { # further massaging if TCG Howell !!
					$boarddata[$i+2] =~ s/NS// ; # excise 'NS' from nspairid '2NS'->'2'
					$boarddata[$i+3] =~ s/NS// ; # excise 'NS' from ewpairid '1NS'->'1'
	      }
			  $hd{$bd_cntr}{'results'}[$timePlayed][1]  = 0 + $boarddata[$i+1] ; # mpn
			  $hd{$bd_cntr}{'results'}[$timePlayed][2]  = $event{'top'} - $boarddata[$i+1] ; # mpe
			  $hd{$bd_cntr}{'results'}[$timePlayed][3]  = $boarddata[$i+2] ; # "ns"
			  $hd{$bd_cntr}{'results'}[$timePlayed][4]  = $boarddata[$i+3] ; # "ew"
			  $hd{$bd_cntr}{'results'}[$timePlayed][10] = 1 + $timePlayed;   # rnd=timePlayed because Barometer mvmnt
			  $hd{$bd_cntr}{'results'}[$timePlayed][11] = $boarddata[$i+5] ; # "OL"

				# split "contlvl+denom declr res"; deal with: double/redouble, PASSOUT = "P/O", AVE/AVE+/AVE-;
			  my $contractstr = $boarddata[$i+4] ;
        $contractstr =~ s/"//g; # remove "
				my ($contract, $declr, $contractresult) = split / /, $contractstr;
				$contract =~ tr/X/*/; $contract =~ s/\s//g; # BBO's double = X, not x; change to '*'

				if (substr($contract,0,1) =~ /\d/) { # if contractlvl not numeric, AVE or P/O
				  $hd{$bd_cntr}{'results'}[$timePlayed][5] = 0 + substr($contract,0,1); # force contractlvl numeric
				  $hd{$bd_cntr}{'results'}[$timePlayed][6] = substr($contract,1,1) ; # contractdenom
				  $hd{$bd_cntr}{'results'}[$timePlayed][7] = $declr ; # declarer
				  if (defined $contractresult) {
					  $hd{$bd_cntr}{'results'}[$timePlayed][8] = 0 + $contractresult ; 
				  } else {
					  $hd{$bd_cntr}{'results'}[$timePlayed][8] = 0 ; 
				  }

	      } elsif ($contract eq 'P/O') { # 'PASS'
          $hd{$bd_cntr}{'results'}[$timePlayed][0] = "PASS";
          $hd{$bd_cntr}{'results'}[$timePlayed][5] = '';
          $hd{$bd_cntr}{'results'}[$timePlayed][6] = "PASS";
          $hd{$bd_cntr}{'results'}[$timePlayed][7] = '';
					$hd{$bd_cntr}{'results'}[$timePlayed][8] = 0 ; 
          $hd{$bd_cntr}{'results'}[$timePlayed][9] = ''; # ETF='' if non-numeric contract
          $hd{$bd_cntr}{'results'}[$timePlayed][11]= ''; # element 11 (OL) was undefined
				} elsif ($contract =~ /A/ ) { # AVE:A==, AVE+:A+- (not played in BBO-land)
          $hd{$bd_cntr}{'results'}[$timePlayed][0] = $boarddata[$i] ; # change nscor to AVE,AVE-,AVE+
          $hd{$bd_cntr}{'results'}[$timePlayed][5] = '';
          $hd{$bd_cntr}{'results'}[$timePlayed][6] = $boarddata[$i] ;
          $hd{$bd_cntr}{'results'}[$timePlayed][7] = '';
					$hd{$bd_cntr}{'results'}[$timePlayed][8] = 0 ; 
          $hd{$bd_cntr}{'results'}[$timePlayed][9] = ''; # ETF='' if non-numeric contract
          $hd{$bd_cntr}{'results'}[$timePlayed][11]= ''; # element 11 (OL) was undefined
				}
				# if ($opt_d) {
				#  print "\tscr=$hd{$bd_cntr}{'results'}[$timePlayed][0], ";
				#  print "mpn=$hd{$bd_cntr}{'results'}[$timePlayed][1], ";
				#  print "mpe=$hd{$bd_cntr}{'results'}[$timePlayed][2], ";
				#  print "ns =$hd{$bd_cntr}{'results'}[$timePlayed][3], ";
				#  print "ew =$hd{$bd_cntr}{'results'}[$timePlayed][4], ";
				#  print "contract=$hd{$bd_cntr}{'results'}[$timePlayed][5]$hd{$bd_cntr}{'results'}[$timePlayed][6] $hd{$bd_cntr}{'results'}[$timePlayed][7], ";
				#  print "res=$hd{$bd_cntr}{'results'}[$timePlayed][8], ";
				# 	my $ETF = defined $hd{$bd_cntr}{'results'}[$timePlayed][9] ? $hd{$bd_cntr}{'results'}[$timePlayed][9] : '';
				#  print "ETF=$ETF, "; 
				#  print "rnd=$hd{$bd_cntr}{'results'}[$timePlayed][10], ";
				#  print "OL =$hd{$bd_cntr}{'results'}[$timePlayed][11]\n";
				# }
			}
		}

	} # end of TCG RESULTS file

	# update movement 
	if ($isHowell) {
		$event{'movement'} ='BAROMETER/ONE WINNER';
	} else {
		$event{'movement'} ='BAROMETER/MITCHELL';
	}


	#######################################################################
	#                     
	#                     Begin Post-processing here
	#
	#######################################################################


	# from ACBlmerge.pl
	# Fill out %hd hash for the JSON file output
	# Package deals for each hand played.  (%hd may contain more hands than were
	# played.)
	foreach my $bnum (sort {$a <=> $b} keys %hd) {
    my ($dealer, $vul) = dealerVul($bnum);
		# fill in %hd hash 'deal'
		$hd{$bnum}{'deal'} = 'W:'. 
		    join(' ', $phd->{$bnum}{'west'}, $phd->{$bnum}{'north'}, 
					        $phd->{$bnum}{'east'}, $phd->{$bnum}{'south'});

		# once is probably enough
		# ( $hd{$bnum}{'totalTricks'}, $hd{$bnum}{'totalTrumps'}) = 
		#    LoTTstats($hd{$bnum}{'west'}, $hd{$bnum}{'north'}, 
		# 						  $hd{$bnum}{'east'}, $hd{$bnum}{'south'}, $hd{$bnum}{'gibdd'});

		# ( $hd{$bnum}{'parNS'}, $hd{$bnum}{'parEW'}, undef, $hd{$bnum}{'parContracts'} ) = 
		#    par($hd{$bnum}, $vul);

		# add hash elements for each $bnum
		# foreach my $fd ('parNS', 'parEW', 'parContracts', 'totalTricks', 'totalTrumps') {
		#   $hd{$bnum}{$fd} = $hd{$bnum}{$fd} if defined $hd{$bnum}{$fd};
		# }
	  # Loop thru all the results, add ETF
		# need to check existence of 'results' hash when reading more than one
		# section, since there may be a different number of boards in the sections
		if (defined $hd{$bnum}{'results'} ) {
			my $timesPlayed = scalar @{$hd{$bnum}{'results'}} + 1;
			# if ( $opt_d ) {
			#  print "Bd $bnum was played $timesPlayed times\n";
			# }
			for my $timePlayed (scalar @{$hd{$bnum}{'results'}} -1 ) {
				next if (not defined $hd{$bnum}{'results'}[$timePlayed]); # when 'times_played' not equal for all bds
				next if ($hd{$bnum}{'results'}[$timePlayed][6] =~ /A/) ;
				next if ($hd{$bnum}{'results'}[$timePlayed][6] =~ /PASS/) ;
				$hd{$bnum}{'results'}[$timePlayed][9]  = 
					 calculateETF( 
						 $hd{$bnum}{'results'}[$timePlayed][5],
						 $hd{$bnum}{'results'}[$timePlayed][6],
						 $hd{$bnum}{'results'}[$timePlayed][7],
						 $hd{$bnum}{'results'}[$timePlayed][8],
						 $bnum,
						 $hd{$bnum}{'gibdd'});
      }
    }
	}

	# display %event
	if ($opt_d) {
	  foreach my $key (sort alpha keys %event) {
			if ($key eq 'mplimits') {
				print "event{mplimits} = [", join ',',@{$event{'mplimits'}},"]\n" ;
				next;
			}
			if ($key eq 'sections') {
				print "event{sections} = [", join ',',@{$event{'sections'}},"]\n" ;
				next;
			}
	 	  print "event{$key} = $event{$key}\n";
	  }
	 	print "\n";
	}

	# display pair data
	# foreach my $pairid (sort alpha keys %pairs) {
	#   foreach my $key (sort alpha keys %{$pairs{$pairid}}) {
	# 	  print "\tpairs{$pairid}{$key} = $pairs{$pairid}{$key}\n";
	# 	}
	# 	print "\n";
	# }

	# remove unneeded (now) keys from %hd: 'north', 'east', ... before we write
	# the JSON file, where they are not desired
	foreach my $bnum (sort numerically keys %hd ) {
		foreach my $dir ('north','east','south','west','parHTML') { # ok, maybe the last one isn't a direction
		  delete $hd{$bnum}{$dir}; 
		}
	}

	$lastmonth = substr $gameid,2,2 ; # use this to clear the keys of
																		# %GameId for the next month
  requirePackage('JSON::PP', 'Creating JSON data mining file');

  my $data = {'creator' => $bname, 'event' => \%event, 'pairs' => \%pairs, 'boards' => \%hd};
  if (! open(JOUT, '>', $dmfname)) {
    print STDERR "Unable to open/write: $dmfname\n"; exit($EXIT_FILE_ERR);
  }
	print STDERR "\n\tProducing JSON file $dmfname\n";
  print JOUT JSON::PP->new->encode($data);

	close(JOUT);  
	close(RESULTS);
  close(ACBLRESULTS);
  close(PBN) ;

} # sortedhtmlfiles list exhausted

sub parseFilename {
	my ($htmlf) = @_ ;
	my ($clubdir, $gameid, $date, $MAE, $hour) ;

	# after 12/2022, I save the html files by CTRL-S from the browser; this method does NOT preserve the filename,
	# 230102.BBO2023-01-02_VACB277004_67422_20A.E.html as they are stored in the TCG archive;
	# instead the browser saves the file according to the HTML tag <title>...</title>, which has a different format:
	# Ex: 2023-01-02 #67419 Mid-Valley Open Mon 6 30.html  grump, grump

	if ($htmlf =~ /BBO/) {
	  ($clubdir, $gameid, $date, $MAE) = $htmlf =~ /(\w+_results)\\.*?(\d{6})\.BBO(\d\d\d\d-\d\d-\d\d).*?\.(\w)\.html/;
	} elsif ($htmlf =~ /Mid-Valley/ ) {
	  ($clubdir, $date, $hour) = $htmlf =~ /(\w+_results)\\\d+\\\d+\\([\d-]+) #\d+ Mid-Valley \w+ \w+ (\d+) \d+\.htm/;
		$MAE = $hour == 1 ? 'A' : $hour == 6 ? 'E' : '?';
		($gameid = $date) =~ s/[\s-]//g ; # remove space & '-'
		$gameid =~ s/^20//; #trim '20' from '2023'
		warn "clubdir $clubdir date $date hour $hour gameid $gameid$MAE\n";
	} else { # not a TCG game
		warn "Not a TCG game, but we'll try anyway.\n";
	  ($clubdir, $gameid, $MAE) = $htmlf =~ /(\w+_results)\\(\d{6})(\w)/;
	}

	return ($clubdir, $gameid, $date, $MAE);
}

sub rankPairs {
	# within each strat, rank all players in eligible in that strat, comprehending ties
	my ($pPlaces, $pstratlist, $psortedpids, $ppairs) = @_ ;
	my @stratlist = @{$pstratlist} ;
	my %sortedpids = %{$psortedpids} ;
	my %pairs = %{$ppairs} ;
	my %Places = %{$pPlaces} ;

	my ($lowest_tie_place, $rankString, %allRank, $pid, @tiedpids, $flt, $Score ) ;
	my $tie_depth = 0 ;

	my   @pidlist ; # array of arrays
	push @{$pidlist[0]}, @{$sortedpids{'A'}}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # all pids
	push @{$pidlist[1]}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # strat B & C pids
	push @{$pidlist[2]}, @{$sortedpids{'C'}} ; # only C pids
	@{$pidlist[0]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[0]} ); # sort descending
	@{$pidlist[1]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[1]} );
	@{$pidlist[2]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[2]} );

  # Places is a hash of arrays: @Places{'A'}=[1,2,3,4,5] e.g.
	foreach $f (@stratlist) {
		$lastPlace{$f} = @{$Places{$f}}[-1] ;
	} 
	# any rank/finish/place beyond $lastPlace{$f} doesn't qualify for $award{$f}

	for (my $indx=0; $indx<scalar @pidlist; $indx++) {
		my $f = $stratlist[$indx] ; # $indx is effectively index of stratlist 
		# print "\nRanking strat $f\n";
		for (my $place=1; $place<=scalar @{$pidlist[$indx]}; $place++) {
			my $oFi = $place - 1 ; # first place in @{$sortedpids[$indx]} is order-of-finish-index (oFi) 0 
			$pid = $pidlist[$indx][$oFi] ;
			$flt = $pairs{$pid}{'Flt'} ;
			$Score = $pairs{$pid}{'Score'} ;
			# print "place $place pid=$pid, Flt=$flt Score=$Score ";

			# look for ties unless this place is beyond the last place in the depth{$f} list
			if ($place > $lastPlace{$f} ) { # beyond last lastPlace{$f} rank?
				# print "is not eligible for award in strat $f\n";
				$allRank{$pid}{$f} = '' ;
				next ;
			} else { # still assigning rank
				# save this 'place', then look ahead to next pids score.
				$lowest_tie_place = $place ; # current stratFinish up for grabs 
				# does the next pair ($oFi+1) have the same score? (tied?) 
				while (  $pairs{$pidlist[$indx][$oFi]}{'Score'} == 
								 $pairs{$pidlist[$indx][$oFi+1]}{'Score'} ) {

					my $nextPairspid = $pidlist[$indx][$oFi+1] ;
					my $nextPairsFlt = $pairs{$nextPairspid}{'Flt'} ;
					push (@tiedpids, $nextPairspid) ; # add first $pid later
					$tie_depth++ ; # count number of other eligible pids tied for this stratFinish
					$place++ ; # advance beyond this pid
					$oFi++ ;
					if ($place >= scalar @{$pidlist[$indx]} ) { # next pid = last pid?
						last;
					}
				}
			}
			if ($tie_depth) { # any ties? 
				push (@tiedpids, $pid) ; # add original pid
				# assign same rankstring to all tied pairs - in this strat f
				foreach my $prid (@tiedpids) {
					my $highest_tie_place = $lowest_tie_place + $tie_depth ;
					$rankString = "$lowest_tie_place" . '/' . "$highest_tie_place" ; # e.g. "2/3"
					$allRank{$prid}{$f} = $rankString ;
				}
				# print " tied ",join ',',@tiedpids," finish=$rankString\n";
				$tie_depth = 0 ; # reset for next nth place tie search
				@tiedpids = () ; # reset the list of tied pids
			} else { # no ties
				# assign rankstring to this pair for strat f unless it is beyond $lastPlace{$f}
				$rankString = "$place" ; # e.g. "3"
				# print " finish=$rankString\n";
				$allRank{$pid}{$f} = $rankString ;
			}
		} # end of loop for this pid for ($place)th place in flight $f
	}
	return %allRank ;
}

sub calcAwards {
#  "Open clubs that run open events concurrent with masterpoint restricted events may add
# the table count [or pair count] from the restricted event to that of their OPEN game for determining the
# masterpoint awards for the open/unrestricted event.
#  "If the Open event is stratified (field divided based upon masterpoint levels into
# additional comparison fields within the event), then this addition only applies to the awards for
# the unrestricted Open field; lower restricted fields are based solely upon the table count within
# their field in the event. This addition may only be used by Open games; Invitational or
# Restricted games are not eligible."
#
# Calculate available awards, for all pairs irrespective of depth of award, in order to deal with ties for last place
# which may require assigning award beyond the depth of award.
	my ($specialFactor, $pprcnt, $pstratlist, $pmplimits) = @_ ;
	my %prcnt = %{$pprcnt} ;
	my @stratlist = @{$pstratlist} ;
	my @mplimits = @{$pmplimits} ; 

	my (%Awards, %M ); # M is masterpoint limit restriction factor, flt dependent

	# calculate M factor for each flt; build @stratlist
	for (my $indx=0; $indx < scalar @mplimits; $indx++) {
		my $flt = $stratlist[$indx] ;
	  if (   $mplimits[$indx] =~ /none/i ) { $M{$flt} = 1.0 ;}
		elsif ($mplimits[$indx] >=300 )      { $M{$flt} = 0.8 ;}
		elsif ($mplimits[$indx] >=200 )      { $M{$flt} = 0.7 ;}
		elsif ($mplimits[$indx] >= 50 )      { $M{$flt} = 0.6 ;}
		elsif ($mplimits[$indx] >= 20 )      { $M{$flt} = 0.5 ;}
		elsif ($mplimits[$indx] >= 10 )      { $M{$flt} = 0.4 ;}
		elsif ($mplimits[$indx] >=  5 )      { $M{$flt} = 0.3 ;}
	}
	# DON'T stop calculating Award at the 'depth' of award; instead, cater to a tie for last place, when 
	# you must go to next place award (beyond the normal 'depth') in order to calculate a combined award
  my ($formula1Calc, $formula2Calc ) ;
	foreach my $flt (@stratlist) {
		if ($prcnt{$flt} > 15) {
			$Awards{$flt}{1} = sprintf("%4.2f", $specialFactor*$M{$flt}*1.50) ; # max award by rule
			$Awards{$flt}{2} = sprintf("%4.2f", $specialFactor*$M{$flt}*1.13) ; # 1.5 * 0.75 
			$Awards{$flt}{3} = sprintf("%4.2f", $specialFactor*$M{$flt}*0.85) ; # 1.5 * 0.75 * 0.75

			# compare
			# 4th place and beyond take the lower result from two formulas: 
			#   (1.5 * 4)/(p+5) where p=4 [0.67]    and    (0.35*prcnt*0.1) (pretend 1.5 limit does not apply)
			$formula1Calc = $specialFactor*$M{$flt}*0.67 ;
			$formula2Calc = $specialFactor*$M{$flt}*0.35*$prcnt{$flt}*0.1 ; # pretend 1.5 limit does not apply
			$Awards{$flt}{4} = sprintf("%4.2f", $formula1Calc < $formula2Calc ? $formula1Calc : $formula2Calc) ;

		  for (my $plc=5; $plc <= $prcnt{$flt}; $plc++ ) {
			  # compare
				# 5th place   "  (1.5 * 4)/(p+5) where p=5 [0.60] and (1/5)*prcnt*0.1 
				# 6th place   "  (1.5 * 4)/(p+5) where p=6 [0.55] and (1/6)*prcnt*0.1
				# 7th place   "  (1.5 * 4)/(p+5) where p=7 [0.50] and (1/7)*prcnt*0.1
				# ...
				$formula1Calc = $specialFactor*$M{$flt}*6/($plc+5) ;
				$formula2Calc = $specialFactor*$M{$flt}*(1/$plc)*$prcnt{$flt}*0.1 ; # pretend 1.5 limit does not apply
				$Awards{$flt}{$plc} = sprintf("%4.2f", $formula1Calc < $formula2Calc ? $formula1Calc : $formula2Calc) ;
			}
		} else { # fifteen or fewer pairs
			$Awards{$flt}{1} = sprintf("%4.2f", $specialFactor*$M{$flt}*$prcnt{$flt}*0.1) ;
			$Awards{$flt}{2} = sprintf("%4.2f", $specialFactor*$M{$flt}*0.70*$prcnt{$flt}*0.1) ;
			$Awards{$flt}{3} = sprintf("%4.2f", $specialFactor*$M{$flt}*0.50*$prcnt{$flt}*0.1) ;
			$Awards{$flt}{4} = sprintf("%4.2f", $specialFactor*$M{$flt}*0.35*$prcnt{$flt}*0.1) ;
		  for (my $plc=5; $plc <= $prcnt{$flt}; $plc++ ) {
			  $Awards{$flt}{$plc} = sprintf("%4.2f", $specialFactor*$M{$flt}*0.1*(1/$plc)*$prcnt{$flt} );
			}
		}
	}
	if ( $specialFactor==99 ) { # if special game, rewrite strat A awards using the General Formula
		my ($B, $R, $P, $T) ;
		$B = ((0.5*$prcnt{'A'})+10)/60 ;
		$R = 7 ; # 'Club Special Game' rating - almost always 7
		# calculate M factor
		my $UL = $mplimits[0] ; # only dealing with strat A ...
	  if (                $UL =~ /none/i ) { $M{'A'} = 1.0 ;}
		elsif ( 3000 <= $UL and $UL < 8000 ) { $M{'A'} = 0.75 + ($UL - 3000)/20000 ;}
		elsif (  500 <= $UL and $UL < 3000 ) { $M{'A'} = 0.50 + ($UL -  500)/10000 ;}
		elsif (  100 <= $UL and $UL <  500 ) { $M{'A'} = 0.40 + ($UL -  100)/4000 ;}
		elsif (                 $UL <  100 ) { $M{'A'} = 0.30 + ($UL       )/1000 ;}
		$P = 0.7 ; # seems to apply to online games after a while; unclear when this restriction began
		$T = 1.25 ; # for pairs events
	
		my $firstOverall = sprintf("%4.2f", ($B * $R * $M{'A'} * $P * $T) ) ; # $S = 1 for single session event
		$Awards{'A'}{1} = $firstOverall ;
		for (my $plc=2; $plc <= $prcnt{'A'}; $plc++ ) {
			$Awards{'A'}{$plc} = sprintf("%4.2f", $Awards{'A'}{$plc-1} * 0.75) ; # 75% of prev finish award
		}
	}

	return (%Awards) ;
}

sub rankAwardReason {
# Assign section ranking, award, and reason for each pair.
# Cut off awards at depth of award, watching for ties.
	my ($pallRanked, $psortedpids, $ppairs, $pstratlist, $pPlaces, $pmyAwards) = @_ ;
	# my ($pallRanked, $psortedpids, $ppairs, $pstratlist, $pmyAwards) = @_ ;
	my %allRanked = %{$pallRanked} ; 
	my %sortedpids = %{$psortedpids} ;
	my %pairs = %{$ppairs} ;
	my @stratlist = @{$pstratlist} ;
	my %Places = %{$pPlaces} ;
	my %myAwards = %{$pmyAwards} ;

	my (%Pts, $pPts, %Rank, $pRank, %Awd, $pAwd, %Rsn, $pRsn ) ; # return list of scalars
	# $Pts{pid}{flt} is temporary store of all possible point awards for all flts for this pid.
	# Sort mulitple possible awards for this pid to identify the largest award

	my ($lowest_tie_place, $highest_tie_place, $finish, $pid, @tiedpids, $flt, $tie_depth ) ;
  my $combinedAward = 0 ; 

	my   @pidlist ; # array of arrays of sortedpids, each of which contains only pids from one strat
	push @{$pidlist[0]}, @{$sortedpids{'A'}}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # all pids
	push @{$pidlist[1]}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # strat B & C pids
	push @{$pidlist[2]}, @{$sortedpids{'C'}} ; # only C pids
	@{$pidlist[0]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[0]} ); # sort descending
	@{$pidlist[1]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[1]} );
	@{$pidlist[2]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[2]} );

	# Loop thru the pidlist, and assign all possible awards from each eligible strat to each pid, 

	for (my $indx=0; $indx<scalar @pidlist; $indx++) { # indx is really just strat, but need it to walk thru 
		                                                 # @pidlist[0,1,2] - shudda made %pidlist{$flt}.  Oh well.
		my $f = $stratlist[$indx] ;
		if ($opt_d) { print "\nScoring strat $f\n" };
		for (my $place=1; $place<=scalar @{$pidlist[$indx]}; $place++) { # place within strat f
			my $oFi = $place - 1 ; # first place in @{$sortedpids[$indx]} is index 0 
			$pid = $pidlist[$indx][$oFi] ;
			$flt = $pairs{$pid}{'Flt'} ;
			$finish = $allRanked{$pid}{$f} ; # finish is "Rank" within strat f
			if ($opt_d) { 
				print "$pid $flt player" ;
				if (! $allRanked{$pid}{$f} ) {
				 	# no award in this strat for this pid
					print " ranked $finish did not finish high enough to earn award\n" ;
				}
			}
			next if ! $allRanked{$pid}{$f} ; # no award in this strat for this pid

			# any ties for this finish?
			# check for ties across strats; lower strat player doesn't combine with higher strat, but instead shares with 
			# lower strat player, if any.  Sheesh.
			if ($finish =~ /(\d+)\/(\d+)/ ) {
				$lowest_tied_finish = $1;
				$highest_tied_finish = $2;
				$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
				for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
					$combinedAward += $myAwards{$f}{$lowest_tied_finish+$indx} ;
				}
				$Pts{$pid}{$f} = sprintf("%4.2f", $combinedAward / ($tie_depth + 1 ) ) ;
				$combinedAward = 0 ; # reinitialize
			} else { # not a tied finish
				$Pts{$pid}{$f} = $myAwards{$f}{$place} ;
			}
			if ($opt_d) { print ", eligible for $Pts{$pid}{$f} pts\n" };
			# end the loop when you've exhausted all the Places for this strat to %Pts{$pid}{$f}
			# last if ((scalar @{$Places{'A'}} == 0 ) and (scalar @{$Places{'B'}} == 0 ) and (scalar @{$Places{'C'}} == 0 ));
		} # end loop of sorted players
	} # end of loop of strats

	my @sortedAllRanked = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } keys %allRanked ;


	# Compare all possible flighted awards and assign the biggest one.

	# Loop thru all pids and all strats again to find the largest award if multiple %Pts{$pid}{$f} entries found for $pid in $f
	#   e.g. could find 5th(A), 3rd(B), 1st(C) for a C pair.  Assign largest award.
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid} ;
		foreach my $f (@stratlist) {
			next if ($flt lt $f ) ; # prevent poaching of lower award by higher strat pids
			next if not defined $Pts{$pid}{$f} ;
			if (scalar keys %{$Pts{$pid}} > 1 ) { # sort mulitple strat Pts awards for 'B' & 'C' pairs
				my @fltlist = sort { $Pts{$pid}{$b} <=> $Pts{$pid}{$a} } (keys %{$Pts{$pid}} ); # sort descending
				$Awd{$pid}  = $Pts{$pid}{$fltlist[0]};
				$Rsn{$pid}  = $fltlist[0] ;
			} elsif ( $Pts{$pid}{$f} ) { # must be 'A' pair
				$Awd{$pid} = $Pts{$pid}{$f} ;
				$Rsn{$pid} = $f ;
			}	
		}
	}

	my $winner = 0;
	# Loop through all pids.  Look for ties.  Deplete $Places{$f} for all strats this pid is eligible for. 
	# If no Places{$f} are available for this pid, then delete %Awd{$pid} & %Rsn{$pid} & %finish{$pid}{$f}
	# If tied for last available Place, all share the award.
	if ($opt_d) { print "\n\n" };
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid}{'Flt'} ; ;
		foreach my $f (@stratlist) {
			next if $flt lt $f ;
			if ($opt_d) { print "Examining $pid $flt finish=$allRanked{$pid}{$f}\($f\)\n" };
			if ( @{$Places{$f}} and ($flt ge $f ) ) { # Any Places left in depth of strat $f for this pid without poaching?
				$winner++;
				# check for ties before depleting Places.  
				# If tied, 
				#  1) deplete Places for each tied pid.  
				#  2) shift @sortedAllRanked list for each tied pid except the original pid
				$finish = $allRanked{$pid}{$f} ; # finish is "Rank" within strat f
				if ($finish =~ /(\d+)\/(\d+)/ ) { # is tied
					$lowest_tied_finish = $1;
					$highest_tied_finish = $2;
					$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
					for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
						shift @{$Places{$f}} ; # deplete Places{$f} for each tied pid
						shift @sortedAllRanked if $indx < $tie_depth ; # advance pidlist 1 less than Places
					}
				} else { # is not tied
					shift @{$Places{$f}} ; # deplete Places{$f}
				}
			} # next $f
		} 
		if (! $winner ) {
			if ($opt_d) { print "Removing award from $pid\n\n" };
			delete $Awd{$pid} ; # beyond the depth of award for all flts
			delete $Rsn{$pid} ;
		} else { # you get to keep your award
			if ($opt_d) { print "Allowing award $Awd{$pid}\($Rsn{$pid}\) for $pid\n\n" };
			$winner = 0; # reset 
		}
		# last test:
		# all Places{$f} empty ?  Then yer done. The remaining pids are, um, not winners.  They are beyond the depth of 
		# despair, er, award.
		if ((scalar @{$Places{'A'}} == 0 ) and (scalar @{$Places{'B'}} == 0 ) and (scalar @{$Places{'C'}} == 0 )) {
			if ($opt_d) { print "No further winners \n" };
		}
	}

  $pPts = \%Pts; $pRank = \%Rank; $pAwd = \%Awd; $pRsn = \%Rsn ;

	return ($pPts, $pRank, $pAwd, $pRsn) ;
}

sub bypid {
	my ($pida, $pidb );

	$pida = $a ;
	$pidb = $b ;

	$pida =~ s/E$//;
	$pidb =~ s/E$//;
	$pida =~ s/N$//;
	$pidb =~ s/N$//;
	$pida =~ s/^\w// ;
	$pidb =~ s/^\w// ;

	$pida <=> $pidb ; # sort ascending

}

# from ACBLmerge.pl
sub insertFile {
  # Copy content of a file to the output stream.
  my ($fname) = @_;
  
  if (!open(IN, '<:crlf', $fname)) {
    print STDERR "Unable to open/read: $fname\n"; exit($EXIT_FILE_ERR);
  }
  while (my $fline = <IN>) {
    # Go through chomp() here so that output file ends up with consistent line
    # termination (CR LF on Windows, LF on Unix, CR on Mac).
    chomp($fline);
		# print OUT $fline, "\n";
    print ACBLRESULTS $fline, "\n";
  }
  
  close(IN);
}

# from ACBLmerge.pl
sub readPBN {
  # Read Portable Bridge Notation (PBN) file format.
  # See: http://www.tistis.nl/pbn/
  # This is not a full parser; it just reads the board number, deal, and
  # double dummy results if present in the variant DoubleDummyTricks tag
  # written by Dealmaster Pro and Bridge Composer.
  my ($fname) = @_;
  my (%hd, $hnum, $deal, $dd, $parsingDD);
  if (!open(FILE, '<:crlf', $fname)) {
    print STDERR "Unable to open/read: $fname\n"; exit($EXIT_FILE_ERR);
  }
  
  # For parsing double dummy results in OptimumResultTable tag
  my %seats = ('E' => 0, 'S' => 1, 'W' => 2, 'N' => 3);
  my %denoms = ('NT' => 0, 'S' => 1, 'H' => 2, 'D' => 3, 'C' => 4);

  while (1) {
    my $fline = <FILE>;
    # Deals are separated by lines of arbitary whitespace.
    if ( !defined $fline || $fline =~ /^\s*$/ ) {
      # Ignore extra white space at the end of the file.
      if (!defined $hnum && !defined $deal) {
        if (!defined $fline) { last; }
        next;
      }
      
      # Record deal if both [Board] and [Deal] tags were found.
      if (!defined $hnum) {
				print STDERR "PBN record for following deal is missing deal number: $deal.\n";
				exit($EXIT_PBN_PARSE_ERR);
      }
      if (!defined $deal) {
				print STDERR "PBN record for hand $hnum is missing deal.\n";
				exit($EXIT_PBN_PARSE_ERR);
      }
      if ($hnum !~ /^\d+$/) {
      	print STDERR "PBN record has nonnumeric deal number: $hnum\n";
      	exit($EXIT_PBN_PARSE_ERR);
      }

      my @hands = split / /, substr($deal,2);
      # PBN notation can start with any hand, but then goes clockwise.
      (my $fhand = substr($deal,0,1)) =~ tr/wnes/WNES/;
      my $woff = ($fhand eq 'W') ? 0 : ($fhand eq 'S') ? 1 : ($fhand eq 'E') ? 2 :
				($fhand eq 'N') ? 3 : -1;
      if ($woff == -1) {
				print STDERR "PBN deal does not start with W,N,E, or S: $fhand\n";
				exit($EXIT_PBN_PARSE_ERR);
      }
      
      $hd{$hnum} = {west => $hands[$woff], north => $hands[($woff+1) % 4],
		    east => $hands[($woff+2) % 4], south => $hands[($woff+3) % 4], gibdd => $dd };

      $hnum=undef; $deal=undef; $dd=undef;
      if (!defined $fline) { last; }
    }
    else {
      chomp($fline);
      if ($fline !~ /^\[/) {
        if ($parsingDD) {
          my ($seat, $denom, $ntricks) = split /\s+/, $fline;
          if (defined $ntricks && $ntricks >=0 && $ntricks <= 13 && int($ntricks) == $ntricks &&
            defined $seats{$seat} && defined $denoms{$denom} ) {
            if ($seat eq 'E' || $seat eq 'W') { $ntricks = 13 - $ntricks; }
            substr($dd, 4*$denoms{$denom} + $seats{$seat}, 1) = 
              $ntricks < 10 ? chr(48 + $ntricks) : chr(55 + $ntricks);
          } 
        }
        next;
      }
      # Parse tag pair.
      my ($tag, $value) = $fline =~ /^\[(\S+) \"(.*)\"\]/;
      $parsingDD = 0;
      if ($tag eq 'Board') { $hnum = $value; }
      if ($tag eq 'Deal')  { $deal = $value; }
      if ($tag eq 'OptimumResultTable')  { $parsingDD = 1; $dd = '-' x 20; }
    }
  }

  close(FILE);
  return \%hd;
}

# taken from ACBLmerge.pl
sub hcphand {
  # Calculate the number of high card points (HCP) in each seat for a board.
  my ($hand) = @_;
  my %hcp;
  foreach my $seat ('west', 'north', 'east', 'south') {
    my $cards = $hand->{$seat};
    my $hcp1 = 0;
    for (my $i=0; $i<length($cards); $i++) {
      if (substr($cards,$i,1) eq 'A') {$hcp1 += 4;}
      elsif (substr($cards,$i,1) eq 'K') {$hcp1 += 3;}
      elsif (substr($cards,$i,1) eq 'Q') {$hcp1 += 2;}
      elsif (substr($cards,$i,1) eq 'J') {$hcp1++;}
    }
    $hcp{$seat} = $hcp1;
  }
  return \%hcp
}

sub buildHCPdataString {
  # Build the string for js HCPdata func
	my ($phd) = @_;
  my (%hd, $hcp, $HCPdata) ;
  $HCPdata = '';
  %hd = %$phd;
  my @bnums = sort numerically keys %hd;

  for my $ix (0..$#bnums) {
    $bnum = $bnums[$ix];
    $hcp = hcphand($hd{$bnum});
    $HCPdata .= "$hcp->{'north'},$hcp->{'south'},$hcp->{'east'},$hcp->{'west'}";
	  if ($ix < $#bnums) {
       $HCPdata .= ","; # suppress final ','
	  }
  }
	return $HCPdata ;
}

sub calculateETF {
  my ($contractLevel, $contractDenom, $declarer, $contractResult, $bnum, $gibdd) = @_;
	if ( $contractDenom !~ /[NSHDC]/ ) {
	  print "bd=$bnum, lvl=$contractLevel, denom=$contractDenom, declr=$declarer, res=$contractResult\n";
		warn "returning with no prize\n";
		return '';
	}
	my ($ddix, $ddixseat);
# from ACBLmerge.pl
# Compute the Extra Trick Factor (ETF), how many tricks better worse than
# the double dummy expectation that declarer achieved.
  ($ddix = $contractDenom) =~ tr/NSHDC/01234/; $ddix <<= 2;            
  ($ddixseat = $declarer) =~ tr/ENWS/0123/;
  $ddix += $ddixseat;
 # $vals[5] + $vals[8] = Contract level + tricks taken relative to level.
 # Double dummy values are tricks that N-S can take even if E-W is declaring.
  my $n = $contractLevel + $contractResult ;
  $n += (($ddixseat % 2) ? 6 - hex(substr($gibdd,$ddix,1)) : hex(substr($gibdd,$ddix,1)) - 7) ;
	# print "ETF: bd:$bnum, ddix=$ddix ddixseat=$ddixseat ddixseat%2=",$ddixseat%2," contract=$contractLevel$contractDenom $declarer $contractResult -> $n\n";
  return $contractLevel + $contractResult + (($ddixseat % 2)  ?
    6 - hex(substr($gibdd,$ddix,1)) : hex(substr($gibdd,$ddix,1)) - 7)  ;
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
sub numerically {$a <=> $b};
sub alpha {$a cmp $b};
sub byGameId {
  # probably very costly in cpu effort

	my ($cluba, $clubb, $datea, $dateb, $GameIda, $GameIdb, $MAEa, $MAEb);
	#$_ = $a ;
	#($cluba, $GameIda ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	#$_ = $b ;
	#($clubb, $GameIdb ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;

	($cluba, $datea, $MAEa ) = $a =~ /(\w*results).*?(\d{6})\.AC(\w)/i ;
	($clubb, $dateb, $MAEb ) = $b =~ /(\w*results).*?(\d{6})\.AC(\w)/i ;
	$GameIda = $datea . $MAEa;
	$GameIdb = $dateb . $MAEb;

	$GameIda cmp $GameIdb
						||
	$cluba cmp $clubb ;
}

# taken from ACBLmerge.pl
sub invokeDDsolver {
  # Invokes DDSOLVER double dummy solver. Currently this is only supported on
  # Windows and Mac OS X.
  my ($phd) = @_;
	my %hd = %$phd;
  
  my $DDSOLVER_BNAME = $^O eq 'MSWin32' ? 'ddsolver.exe' : 'ddsolver';
  my $ddsolvername = "C:\\ACBLmerge\\" . $DDSOLVER_BNAME;
  if (! -x $ddsolvername) {
    # Program not found in same directory as ACBLmerge.pl (or Mac subdirectory)
    $ddsolvername = $DDSOLVER_BNAME;
  }

  my $tmpfnameIn  = appDir() . "ddsolver$$.in.tmp";
  my $tmpfnameOut = appDir() . "ddsolver$$.out.tmp";
	if ( !open(FILE, '>', $tmpfnameIn) ) {
	  print STDERR "Unable to open/write temporary file: $tmpfnameIn\n";
	  exit($EXIT_FILE_ERR);
	}

  my @hnums = sort {$a <=> $b} keys %hd;
  my $nhands = scalar(@hnums);

	# Create a temporary file to feed to DDSOLVER.
  foreach my $hnum (@hnums) {
    print FILE join(' ', ($hd{$hnum}{'west'}, $hd{$hnum}{'north'},
		     $hd{$hnum}{'east'}, $hd{$hnum}{'south'}) ),
    ":", '-' x 20, "\x0a";
  }
  close(FILE);

  my $cmd = "\"$ddsolvername\" \"$tmpfnameIn\" \"$tmpfnameOut\"";
	$cmd .= " -q" ;
  my $rc = system($cmd);
	# unlink($tmpfnameIn);
  
  if ( $rc == 0x100 ) {
    print STDERR <<"END";

  Command failed: $cmd
    
  The most likely reason is that the double dummy program ($DDSOLVER_BNAME) can
  not be found in the same directory as ACBLmerge.pl or on the system search
  path. Without $DDSOLVER_BNAME, double double analysis can not be performed.
END

    exit($EXIT_DDSOLVER_NOT_ON_PATH);
  }
  elsif ( $rc != 0 ) {
    print STDERR "\n  Command failed: $cmd\n\n  Error code: $rc\n";
    exit($EXIT_DDSOLVER_EXEC_ERROR);
  }
  
  my ($fh, $fline, $ddsolveWorks);
  if (! open($fh, '<', $tmpfnameOut)) {
    print STDERR "Unable to open/read: $tmpfnameOut\n";
    exit($EXIT_FILE_ERR); 
  }
  while ( $fline = <$fh> ) {
    my $hnum = shift @hnums;
    if ($fline =~ /^Error/) { next; }
    chomp($fline);
    if ($fline !~ /^[2-9AKQJT.]{16} [2-9AKQJT.]{16} [2-9AKQJT.]{16} [2-9AKQJT.]{16}:[0-9A-D]{20}/ ) { last; }
    my @fd = split /:/, $fline;
    $hd{$hnum}{'gibdd'} = $fd[1];
    $ddsolveWorks = 1;
  }
  close($fh);
	unlink($tmpfnameOut);

  if (!$ddsolveWorks) {
    print STDERR "Warning: double dummy analysis seemed to have failed. No results found.\n";
  }
  return \%hd;
}

# taken from ACBLmerge.pl
sub getLeader { # provide $declarer, return opening leader (unless lead out of turn!)
	my ($declr) = @_ ;

	my $leader = $declr eq 'N' ? 'E' : 
	               $declr eq 'E' ? 'S' : 
								   $declr eq 'S' ? 'W' : 
									   $declr eq 'W' ? 'N' : '?' ;
	return $leader ;
}

# taken from ACBLmerge.pl
sub htmlsuit {
	my ($suit) = @_ ;
	my $htmlsuit ;
	if    ($suit eq 'S') { $htmlsuit = '<br>&spades;'; }
  elsif ($suit eq 'H') { $htmlsuit = '<br>&hearts;'; }
  elsif ($suit eq 'D') { $htmlsuit = '<br>&diams;'; }
  elsif ($suit eq 'C') { $htmlsuit = '<br>&clubs;'; }
  else {
    $htmlsuit = '?';
		# if ( $opt{'quiet'} ) {
		#   print STDERR "Unexpected lead suit designation: $suit (not C D H S).\n";
		# }
  }	
	return $htmlsuit ;
}

# taken from ACBLmerge.pl
sub invokeLeadsolver {
	# Adds mouseover pop-up over OL with lead-analysis for one deal.  Invokes
	# LEADSOLVER which utilizes double dummy solver internally.  Creates a file
	# with the number of defensive tricks resulting from the lead of each card
	# in the opening leader's hand.  leadsolver expects hand data like that
	# found in a PBN file: 
	# W:T5.K4.652.A98542 K6.QJT976.QT7.Q6 432.A.AKJ93.JT73 AQJ987.8532.84.K 
	# Hands are clockwise, starting with the one indicated by the first letter.  
	# If the first hand designator is missing, West is assumed
	# Returns a hash where keys=each unique LeadCard, value=# tricks available

	my ($bnum, $pdeal, $declr, $Contract) = @_;
  my %hd; %hd = %$pdeal if defined $pdeal;
	print STDERR "bnum=$bnum, declr=$declr, Contract=$Contract pdeal is null\n" if !%hd ;
	# print "declr=$declr   Contract=$Contract\n";
	return '' if !%hd ;
  
	my $leader = getLeader($declr) ;

	# my $denom = substr($Contract,2,1);

	# (my $SCRIPTPATH = $0) =~ s/[^\\\/]*$//;
  my $LEADSOLVER_BNAME = 'leadsolver.exe' ;
  # First check for leadsolver.exe executable in \ACBLmerge\Lead-Solver subdirectory 
	my $leadsolvername = "C:\\ACBLmerge\\Lead-Solver\\" . $LEADSOLVER_BNAME;

  my $tmpfnameIn  = appDir() . "leadsolverBd$bnum$Contract$declr$$.in.tmp";
  my $tmpfnameOut = appDir() . "leadsolverBd$bnum$Contract$declr$$.out.tmp";

	# print "tmpfnameIn = $tmpfnameIn \ntmpfnameOut = $tmpfnameOut\n";

  if ( !open(FILE, '>', $tmpfnameIn) ) {
    print STDERR "Unable to open/write temporary file: $tmpfnameIn\n";
    exit($EXIT_FILE_ERR); 
  }

  # Create a temporary file with one deal to feed to LEADSOLVER.
	# foreach my $seat (keys %hd) {
	# 	$hd{$seat} =~ s/10/'T'/; # sometimes '10' didn't get changed to 'T'; makes leadsolver unhappy
	# 	my $dash = chr(0x97);
	# 	$hd{$seat} =~ s/$dash//g;   # void indicator '-' 0x97 unprintable;       "
	# }
  print FILE join(' ', ($hd{'west'}, $hd{'north'}, $hd{'east'}, $hd{'south'}) ), "\x0a";
  close(FILE);
  
	# my $cmd = "\"$leadsolvername\" -q -l $leader 1$denom \"$tmpfnameIn\" \"$tmpfnameOut\"";
  my $cmd = "\"$leadsolvername\" -q -l $leader $Contract \"$tmpfnameIn\" \"$tmpfnameOut\"";
	# print "trying cmd \n$cmd\n";
	
	# $cmd .= " -q" if $opt{'quiet'};
  my $rc = system($cmd);
	unlink($tmpfnameIn);
  
  if ( $rc == 0x100 ) {
    print STDERR <<"END";

  Command failed: $cmd
    
  The most likely reason is that the double dummy program ($LEADSOLVER_BNAME) can
  not be found in the same directory as ACBLmerge.pl or on the system search
  path. Without $LEADSOLVER_BNAME, double double analysis can not be performed.
END

    exit($EXIT_LEADSOLVER_NOT_ON_PATH );
  }
  elsif ( $rc != 0 ) {
    print STDERR "\n  Command failed: $cmd\n\n  Error code: $rc\n";
    exit($EXIT_LEADSOLVER_EXEC_ERROR);
  }
  
  my ($fh, $fline, $leadsolveWorks, %leadcardTricks);
  if (! open($fh, '<', $tmpfnameOut)) {
    print STDERR "Unable to open/read: $tmpfnameOut\n";
    exit($EXIT_FILE_ERR); 
  }
  while ( $fline = <$fh> ) {
    if ($fline =~ /^Error/) { next; }
    if ($fline =~ /Frequency/) { next; }
    if ($fline =~ /^Ld/) { next; }
    chomp($fline);

		if ($fline =~ /^(\S{2})\s{2}(\d+)\.00/ ) {
			$leadcardTricks{$1} = $2;
      $leadsolveWorks = 1;
    }
  }
  close($fh);
	unlink($tmpfnameOut);

  if (!$leadsolveWorks) {
    print STDERR "Warning: leadsolver analysis seemed to have failed. No results found.\n";
	}

  return \%leadcardTricks;
}

sub byStratByScore {
	our %pairs ;
	# sort highest score to lowest score for each strat 
	my ($pida, $pidb, $scorea, $scoreb, $flta, $fltb );

	$pida = $a ;
	$pidb = $b ;

	$flta = $pairs{$pida}{'Flt'} ; # sort ascending A, B, B
	$fltb = $pairs{$pidb}{'Flt'} ;

	$scorea = $pairs{$pida}{'Score'} ; # sort descending
	$scoreb = $pairs{$pidb}{'Score'} ;

	$flta cmp $fltb
	       ||
	$scoreb <=> $scorea ;
}

sub bytrickcountbysuitbycard {
# Adds mouseover pop-up over OL with lead-analysis. RWG2.5
	our %leadcardTricks ;
	# sort highest to lowest for each item: trickcount; suit ; card
	my ($trickcounta, $trickcountb, $suita, $suitb, $carda, $cardb, $cardahex, $cardbhex );

	($suita, $carda) = $a =~ /(\w)(\w)/ ; 
	($suitb, $cardb) = $b =~ /(\w)(\w)/ ; 
	$trickcounta     = $leadcardTricks{$a};
	$trickcountb     = $leadcardTricks{$b};

	$carda =~ tr/TJQKA/ABCDE/; # change card to hex char
	$cardb =~ tr/TJQKA/ABCDE/; 
	$cardahex = hex($carda);   # change hex char to numeric value
	$cardbhex = hex($cardb);

	$trickcountb <=> $trickcounta
	        ||
	$suitb cmp $suita
	        ||
	$cardbhex <=> $cardahex;
}

# taken from ACBLmerge.pl
sub appDir {
  # Returns the user's application directory for ACBLmerge.
  my $dname = 
    ($^O eq 'MSWin32') ? $ENV{'APPDATA'} . '\\ACBLmerge\\' : $ENV{'HOME'} . '/.ACBLmerge/';
  if (!-d $dname && !mkdir($dname)) {
    print STDERR "Unable to create per user application directory: $dname\n";
    exit($EXIT_MAKE_APPDIR_FAIL);
  }
  return($dname);
}

# taken from ACBLmerge.pl
sub ddmakeshand {
  # Print HTML table of double dummy makable contracts for each side.
  # $hd{'dd'} encodes number of tricks the N-S can make if lead is from
  # SENW respectively (note SENW is CCW not the expected CW as bridge is
  # played) for each of the five denominations. A=10, B=11, etc.
  my ($hd) = @_;
	# my $dd = $hd->{'dd'};
  my $dd = $hd->{'gibdd'};
  my @denoms = ('NT', '&spades;', '&hearts;', '&diams;', '&clubs;');

	# skip this line - we'll keep the one we have
	# print OUT '    <td>', "\n";
	# print OUT '      <table class="DDmakes">', "\n";
  my $str = '      <table class="DDmakes">' . "\n";
	# print OUT '        <tr><td><span class="ul">Double Dummy Makes</span></td></tr>', "\n";
  $str .= '        <tr><td><span class="ul">Double Dummy Makes</span></td></tr>' . "\n";
  for my $i (0..1) {
    # Number of character display. Used to determine when to wrap the
    # double dummy output.
    my $nchar = 0;
		# print OUT '        <tr><td>';
    $str .= '        <tr><td>';
		# if ($i==0) { print OUT 'NS:'; } else { print OUT 'EW:';}
    if ($i==0) { $str .= 'NS:'; } else { $str .= 'EW:';}
    # S1 is string of makeable contracts (from at least one side).
    # S2 is string of unmakeable contracts (from at least one side).
    my $s1 = ''; my $s2 = '';
    for (my $j=4; $j>=0; $j--) {
      my ($t1, $t2);
      if ($i==0) {
        # T1 = North tricks; T2 = South tricks
				# $t1 = hex substr($dd,$j*4+1,1); $t2 = hex substr($dd,$j*4+3,1); # RWG2.1
        $t1 = hex substr($dd,$j*4+3,1); $t2 = hex substr($dd,$j*4+1,1);
      }
      else {
        # T1 = East tricks; T2 = West tricks
        $t1 = hex substr($dd,$j*4,1); $t2 = hex substr($dd,$j*4+2,1);
        $t1 = 13 - $t1; $t2 = 13 - $t2;
      }
      
      if ($t1 > 6 || $t2 > 6) {
        # At least one side can make a contract in this denomination.
        if ($t1 == $t2) {
          $s1 .= '&nbsp;' . ($t1-6); $nchar += 3;
        }
        else {
          $s1 .= '&nbsp;';
          if ($t1 > 6) {$s1 .= ($t1-6) . '/'; } else {$s1 .= '-/';}
          if ($t2 > 6) {$s1 .= ($t2-6); } else {$s1 .= '-'};
          $nchar += 5;
        }
        if ($j == 2 || $j == 3) {
          $s1 .= '<span class="hs">' . $denoms[$j] . '</span>';
        }
        elsif ($j == 3) {
          $s1 .= '<span class="ds">' . $denoms[$j] . '</span>';
        }
        else {
          $s1 .= $denoms[$j];
        }
        if ($j == 0) { $nchar++; }
      }
      
      if ($t1 <= 6 || $t2 <= 6) {
        # At least one side fails in this denomination.
        $s2 .= ' ' . $denoms[$j];
        if ($t1 == $t2) {
          $s2 .= $t1; $nchar += 3;
        }
        else {
          $s2 .= $t1 . '/' . $t2; $nchar += 5;
        }
        if ($j == 0) { $nchar++; }
      }

    }
		# print OUT $s1;
    $str .= $s1;
    if ($s2 ne '') {
			# if ($nchar > 23) { print OUT '<br>' . '&nbsp;' x 5; }
      if ($nchar > 23) { $str .= '<br>' . '&nbsp;' x 5; }
			# print OUT '&nbsp;<span class="ddfail">' . $s2 . '</span>';
      $str .= '&nbsp;<span class="ddfail">' . $s2 . '</span>';
    }
		# print OUT '</td></tr>', "\n";
    $str .= '</td></tr>' . "\n";
  }
	# print OUT '      </table>', "\n";
	$str .= '      </table>' . "\n";
	# keep the one we have
	# print OUT '    </td>', "\n";

	return $str ;
}

# MODIFIED from ACBLmerge.pl
sub LoTTstats {
  # Computes Law of Total Tricks (LoTT) statistics:
  # 1. Sum of trump length in best fits for N-S and E-W
  # 2. Sum of tricks taken in best fit(s) for N-S and E-W. If there
  #    are multiple fits of the same length, use the fit that yields
  #    the maximum number of tricks 
  my ($west,$north,$east,$south,$dd) = @_; # pointer to a single board with %hd: $phd{$bnum}
	# warn "n:$north e:$east s:$south w:$west\n";
	# warn "\tdd: $dd\n";

  my $total_tricks = 0;
  my $total_trumps = 0;
  for my $i (0..1) {
  	my (@h1, @h2);
    if ($i==0) {
      @h1 = split /\./, $north;
      @h2 = split /\./, $south;
    }
    else {
      @h1 = split /\./, $east;
      @h2 = split /\./, $west;
    }
    my $best_fit_length = 0;
    my $best_fit_tricks = 0;
    # Start at 1 rather than 0 because NT contracts are considered for LoTT.
    for (my $j=1; $j<=4; $j++) {
      my ($t1, $t2);
      if ($i==0) {
				# T1 = North tricks; T2 = South tricks
				$t1 = hex substr($dd,$j*4+1,1); $t2 = hex substr($dd,$j*4+3,1);
      }
      else {
				# T1 = East tricks; T2 = West tricks
				$t1 = hex substr($dd,$j*4,1); $t2 = hex substr($dd,$j*4+2,1);
				$t1 = 13 - $t1; $t2 = 13 - $t2;
      }
      # LoTT assumes contract is played in best seat.
      my $fit_tricks = ($t1 > $t2) ? $t1 : $t2;
      my $fit_length = (defined $h1[$j-1] ? length($h1[$j-1]) : 0) +
				(defined $h2[$j-1] ? length($h2[$j-1]) : 0);
      if ($fit_length > $best_fit_length ||
	  		($fit_length == $best_fit_length && $fit_tricks > $best_fit_tricks)){
				$best_fit_tricks = $fit_tricks;
				$best_fit_length = $fit_length;
      }
    }
    $total_tricks += $best_fit_tricks;
    $total_trumps += $best_fit_length;
  }
  return ($total_tricks, $total_trumps);
}

# taken from ACBLmerge.pl
sub rawscore {
  # Computes score for undoubled contract or a doubled contract with
  # for a given number of undertricks. These are the only possibilities
  # for a par contract (aside from a passed out deal). 
  #
  # DENOM  - 0 = NT, 1 = Spades, 2 = Hearts, 3 = Diamonds, 4 = Clubs
  #          (same order as results from double dummy solver); -1 undertricks
  # TRICKS - For making contracts (7-13); otherwise, number of undertricks.
  # ISVUL  - True if vulnerable
  my ($denom, $tricks, $isvul) = @_;
  my ($level, $score);
  if ($denom == -1) {
    if ($isvul) { return -300 * $tricks + 100; }
    if ($tricks <= 3) { return -200 * $tricks + 100; }
    return -300 * $tricks + 400;
  }
  else {
    $level = $tricks - 6;
    my $game_bonus = 0;
    if ($denom == 0) {
      $score = 10 + 30 * $level;
      $game_bonus = 1 if $level >= 3;
    }
    elsif ($denom == 1 || $denom == 2) {
      $score = 30 * $level;
      $game_bonus = 1 if $level >= 4;
    }
    else {
      $score = 20 * $level;
      $game_bonus = 1 if $level >= 5;
    }
    if ( $game_bonus ) { $score += ($isvul ? 500 : 300); } else {$score += 50;}
    # Slam and Grand Slam bonuses
    $score += ($isvul ?  750 : 500 ) if $level == 6;
    $score += ($isvul ? 1500 : 1000) if $level == 7; 
  }
  return $score;
}

# taken from ACBLmerge.pl
sub par {
  # Computes the par result and contract.
  my ($hd, $vul) = @_;
  
  # In principle, the par contract is easy to understand -- it is the
  # contract beyond which neither side can bid to improve their result.
  # But in determining the par contract, a number of subtleties arise.
  #
  # 1. If neither side can make anything (very rare), 0 (passed out) is
  #    the par result.
  # 2. There may be multiple par contracts, e.g. both 4H and 4S or 5C and
  #    5D if they take the same number of tricks, 3N and 5C/5D, 3m and 2M,
  #    or multiple contracts in which a sacrifice costs the same number of
  #    undertricks.
  # 3. If only one seat can make the par contract that should be indicated,
  #    i.e. 4H-E instead of 4H-EW.
  # 4. When a sacrifice is not the par result, the highest scoring contract
  #    may not be the par contract. For example, if there is a vulnerable 
  #    down two sacrifice (+500) against a vulnerable 4H (+620), but 5D (+600)
  #    also makes, then +600 is the par result.
  # 5. If both sides can make the same contract (typically 1N) we have a
  #    "hot" situation in game theory where the first side to bid it will
  #    win. Par should be reported as +-VAL rather than 0. In extremely
  #    rare perverse cases (think Victor Mollo), both sides may be able
  #    to make the same game. If the vulnerabilities are different, we
  #    end up with something like +620/-420.

  my $dd = $hd->{'gibdd'};
  my $DEBUG = '';
  ## return (0, 0, 'Par: Pass Out', ['PASS']) if $hd->{'gibdd'} !~ /^8787/;

  # Two elements because par calculation will run from each side just in
  # case there is a "hot" situation.
  my @par_denom   = (-1, -1);  # 0-4 = NT,S,H,D,C
  my @par_tricks  = (6, 6);    # Initial "contract" beats 0 NT
  my @par_score   = (0, 0);
  my @par_sacut   = (0, 0);    # Undertricks for sacrifice (0 if not sac)
  
  # Best making contract other side had before it was beat by the final
  # par contract. Need this when determining alternate par contracts.
  my @lpar_denom  = (-1, -1);
  my @lpar_tricks = (0 , 0);
  
  # Allocate once for efficiency.
  my ($i, $j, $k);
  my ($new_score_flag, $new_par_tricks, $new_par_denom);
  my ($isvul, $ut, $t1, $t2, $tt, $score);

  # Find best par result for N-S ($i==0) or E-W ($i==1). These will
  # nearly always be the same, but when we have a "hot" situation
  # they will not be.  
  for $i (0..1) {
    # Start with the with the offensive side ($current_side = 0) and alternate
    # between sides seeking to improve the result for the current side.
    my $current_side = 0; my $both_sides_once_flag = 0;
    while (1) {
      # Find best contract for current side that beats current contract.
      # Choose highest contract if results are equal.
      $k = ($i + $current_side) % 2;
      $isvul = ($vul eq 'Both') || ($k ? $vul eq 'E-W' : $vul eq 'N-S');
      $new_score_flag = 0;
      
      for ($j=0; $j<=4; $j++) {
				# $TT is the maximum number of tricks current side can take in denomination.
				$t1 = $k ? 13 - hex substr($dd,$j*4,1)   : hex substr($dd,$j*4+1,1);
				$t2 = $k ? 13 - hex substr($dd,$j*4+2,1) : hex substr($dd,$j*4+3,1);
        $tt = ($t1 > $t2) ? $t1 : $t2;
        
        if ($tt > $par_tricks[$i] || ( $tt == $par_tricks[$i] && $j < $par_denom[$i] ) )  {
          # Can bid higher and make contract.
          $score = rawscore($j, $tt, $isvul);
          print "$i $current_side S$j, $tt, ", $isvul ? 'V' : 'NV', " $score  " if $DEBUG;
        }
        else {
          # Bidding higher in this denomination will not beat previous denomination
          # and may be a sacrifice.
          $ut = $par_tricks[$i] - $tt;
          if ($j >= $par_denom[$i]) {
            # Sacrifices higher than 7N are not permitted (but long ago
            # the official rules did not prohibit bidding higher than 7N!)
            if ($par_tricks[$i] == 13) { next; }
            # It will be necessary to bid one level higher, resulting in
            # one more undertrick.
            $ut++;
          }
          # Not a sacrifice (due to $new_par_tricks > $par_tricks[$i])
          if ($ut <= 0) { next; }
          # Compute sacrifice.
          $score = rawscore(-1, $ut, $isvul);
          print "$i $current_side U$j, $ut ", $isvul ? 'V' : 'NV', " $score  " if $DEBUG
        }
        $score = -$score if $current_side == 1;

        if (($current_side == 0 && $score > $par_score[$i]) ||
            ($current_side == 1 && $score < $par_score[$i])) {
          $new_score_flag = 1;
          $par_score[$i] = $score;
          $new_par_denom = $j;
          if (($current_side == 0 && $score > 0) ||
              ($current_side == 1 && $score < 0) ) {
            # New par score from a making contract.
            $new_par_tricks = $tt; $par_sacut[$i] = 0;
          }
          else {
            # New par score from a sacrifice contract.
            $new_par_tricks = $tt + $ut; $par_sacut[$i] = $ut;
          }
        }
        print "\n" if $DEBUG
      }
      if ($new_score_flag) {
         $lpar_tricks[$i] = $par_tricks[$i];
         $lpar_denom[$i]  = $par_denom[$i];
         $par_tricks[$i]  = $new_par_tricks;
         $par_denom[$i]   = $new_par_denom;
      }
      if ($DEBUG) {
        printf "par: %5d  %d %d  new_flag: %d\n", $par_score[$i], $par_denom[$i],
        $par_tricks[$i], $new_score_flag;
        printf "lpar: %d %d\n", $lpar_denom[$i], $lpar_tricks[$i];
      }
      
      if (! $new_score_flag && $both_sides_once_flag) { last; }
      $both_sides_once_flag = 1;
      $current_side = 1 - $current_side;
    }
    print "---\n" if $DEBUG
  }

  # Construct par HTML string and a JSON based representation.
  if ($par_score[0] == 0) {
    # Neither side can make anything.
    return (0, 0, 'Par: Pass Out', ['PASS']);
  }

  my @denomHTML = ('NT', '&spades;', '<span class="hs">&hearts;</span>',
		'<span class="ds">&diams;</span>', '&clubs;');
  my $denomLetters = 'NSHDC';

  my $str = 'Par: ';
  my @par_contracts = ();

  my $ishot = ($par_score[0] == $par_score[1] && $par_denom[0] == $par_denom[1]);
  # Will almost always execute this loop only once.
  for $i (0..1) {
    my @strpar = ();
    my $bidplus6;
    if ( $par_sacut[$i] > 0 ) {
      # Par contract is a sacrifice.
      if ( $par_score[$i] > 0 ) { $str .= '+' }
      $str .= $par_score[$i] . ' ';
      # $DR = 0 -> EW, 1 -> NS (which side is sacrificing)
      my $dr = ($par_score[$i] > 0) ? 0 : 1;
      # There may be multiple sacrifice contracts. Note: These can be at a different
      # level. For example, 4S*-1 might be the lowest par contract over a making 4H
      # contract but 5C*-1 might also be a par contract. Any other sacrifice contracts
      # must be in a lower ranking denomination than the par denomination found above
      # because the highest ranking denomination is always found above.
      for ($j=$par_denom[$i]; $j<=4; $j++) {
        # T1 = North/East tricks; T2 = South/West tricks
        $t1 = hex substr($dd,$j*4+$dr,1); $t2 = hex substr($dd,$j*4+2+$dr,1);
        # If sacrifice against N-S, convert to number of tricks E-W can take.
        if ($dr==0) { $t1 = 13 - $t1; $t2 = 13 - $t2; }
        $tt = ($t1 > $t2) ? $t1 : $t2;
        $bidplus6 = $par_tricks[$i];
        # Alternate sacrifice contract may be one level higher. 
        $bidplus6++ if $par_tricks[$i] == $lpar_tricks[$i] && $j >= $lpar_denom[$i];
        # Can't be < because then we would have found a better par contract above.
        if ($bidplus6 - $par_sacut[$i] != $tt) { next; }

        my $stmp    = $bidplus6 - 6 . $denomHTML[$j] . '*-';
        my $JSONpar = $bidplus6 - 6 . substr($denomLetters,$j,1) . '*-';
        if ($dr==0) {
          if ($t1 == $tt) { $stmp .= 'E'; $JSONpar .= 'E'; }
          if ($t2 == $tt) { $stmp .= 'W'; $JSONpar .= 'W'; }
        }
        else {
          if ($t1 == $tt) { $stmp .= 'N'; $JSONpar .= 'N'; }
          if ($t2 == $tt) { $stmp .= 'S'; $JSONpar .= 'S'; }
        }
        $JSONpar .= '-' . $par_sacut[$i];
        push @strpar, $stmp;
        push @par_contracts, $JSONpar;
      }
      $str .= join('/', @strpar) . '-' . $par_sacut[$i];
    }
    else {
      # Par contract is a makeable contract.
      if ( $ishot ) { $str .= '&plusmn;'; }
      elsif ( $par_score[$i] > 0 ) { $str .= '+' }
      $str .= $par_score[$i] . ' ';
      # $DR = 0 -> EW, 1 -> NS (which side is making)
      my $dr = ($par_score[$i] < 0) ? 0 : 1;

      # If spades or diamonds is the par contract, lower major / minor may also
      # be a par contract.
      my $ke = ($par_denom[$i] == 1 || $par_denom[$i] == 3) ? 1 : 0;
      for ($j=$par_denom[$i]; $j<=$par_denom[$i]+$ke; $j++) {
        # T1 = North/East tricks; T2 = South/West tricks
        my $t1 = hex substr($dd,$j*4+$dr,1); my $t2 = hex substr($dd,$j*4+2+$dr,1);
        if ($dr==0) { $t1 = 13 - $t1; $t2 = 13 - $t2; }
        my $tt = ($t1 > $t2) ? $t1 : $t2;
        if ($tt < $par_tricks[$i]) { next; }
        my $stmp    = $par_tricks[$i] - 6 . $denomHTML[$j] . '-';
        my $JSONpar = $par_tricks[$i] - 6 . substr($denomLetters,$j,1) . '-';
        if ($dr == 0 || $ishot) {
          if ($t1 == $tt) { $stmp .= 'E'; $JSONpar .= 'E'; }
          if ($t2 == $tt) { $stmp .= 'W'; $JSONpar .= 'W'; }
        }
        if ($dr == 1 || $ishot) {
          if ($t1 == $tt) { $stmp .= 'N'; $JSONpar .= 'N'; }
          if ($t2 == $tt) { $stmp .= 'S'; $JSONpar .= 'S'; }
        }
        push @strpar, $stmp;
        push @par_contracts, $JSONpar;
      }
      
      # Deal with special case of 3N/5m (+400/600)
      if ($par_denom[$i] == 0 && $par_tricks[$i] == 9) {
        for $j (3..4) {
          # T1 = North/East tricks; T2 = South/West tricks
          $t1 = hex substr($dd,$j*4+$dr,1); my $t2 = hex substr($dd,$j*4+2+$dr,1);
          if ($dr==0) { $t1 = 13 - $t1; $t2 = 13 - $t2; }
          $tt = ($t1 > $t2) ? $t1 : $t2;
          if ($tt != 11) { next; }
          my $stmp    = '5' . $denomHTML[$j] . '-';
          my $JSONpar = '5' . substr($denomLetters,$j,1) . '-';
          if ($dr == 0) {
            if ($t1 == $tt) { $stmp .= 'E'; $JSONpar .= 'E'; }
            if ($t2 == $tt) { $stmp .= 'W'; $JSONpar .= 'W'; }
          }
          else {
            if ($t1 == $tt) { $stmp .= 'N'; $JSONpar .= 'N'; }
            if ($t2 == $tt) { $stmp .= 'S'; $JSONpar .= 'S'; }
          }
          push @strpar, $stmp;
          push @par_contracts, $JSONpar;
        }
      }
      
      # Deal with special case of 2S/2H (+110) which may have 3C and 3D
      # as additional par contract(s).
      if ($par_denom[$i] <=2 && $par_score[$i] == 110) {
        # Check if 3C and 3D make.
        for my $j (3..4) {
          my $t1 = hex substr($dd,$j*4+$dr,1); my $t2 = hex substr($dd,$j*4+2+$dr,1);
          if ($dr==0) { $t1 = 13 - $t1; $t2 = 13 - $t2; }
          my $tt = ($t1 > $t2) ? $t1 : $t2;
          if ($tt != 9) { next; }
          my $stmp    = '3' . $denomHTML[$j] . '-';
          my $JSONpar = '3' . substr($denomLetters,$j,1) . '-';
          if ($dr == 0) {
            if ($t1 == $tt) { $stmp .= 'E'; $JSONpar .= 'E'; }
            if ($t2 == $tt) { $stmp .= 'W'; $JSONpar .= 'W'; }
          }
          else {
            if ($t1 == $tt) { $stmp .= 'N'; $JSONpar .= 'N'; }
            if ($t2 == $tt) { $stmp .= 'S'; $JSONpar .= 'S'; }
          }
          push @strpar, $stmp;
          push @par_contracts, $JSONpar;
        }
      }
      $str .= join('/', @strpar);

    }

    if (!$ishot || $par_denom[0] == $par_denom[1]) { last; }
    
    # Extremely rare case of alternate hot contracts, e.g. each side
    # can sacrifice in 3C* or 3D* respectively for -100 against 2N
    # making +120 in either direction.
    if ($i == 0) { $str .= ', '; }
  }

  # Return par score for N-S and E-W (same unless situation is hot) and HTML string. 
  # 0 + coerces internal Perl datatype to numeric, yielding an unquoted value in 
  # JSON output.
  return (0 + $par_score[0], -$par_score[1], $str, \@par_contracts);
}

# taken from ACBLmerge.pl
sub requirePackage {
  # FUNCTIONALTY - Optional description of software functionality requiring the package.
  my ($packageName, $functionality) = @_;

  eval "require $packageName";
  if ($@) {
    if ($^O ne 'MSWin32') {
      print STDERR <<"DONE";
$functionality
requires the $packageName Perl package.
Please install it. Automatic package installation is only provided for the
ActiveState distribution on Windows. If you have CPAN installed, the following
command might work:

  cpan -i $packageName  

DONE
      exit($EXIT_NEED_PERL_PACKAGE);
    }
    
    my $cmd = "ppm install $packageName";

      print STDERR <<"DONE";
$functionality
requires the $packageName Perl package.
Trying to install this package (and any dependencies) automatically
using the ActivePerl Perl Package Manager (PPM) ...

  Executing: $cmd

Package installation could take a couple of minutes.

DONE

    my $result = system($cmd);
    
    eval "require $packageName";
    if ($@) {
      print STDERR <<"DONE";
Attempt to install $packageName Perl package failed. Possible reasons
include: (1) Unable to install to Perl package area (you may need
Administrator permissions), (2) PPM is not on the System search path,
(3) Using Strawberry Perl instead of ActiveState Perl, or (4) there is
no network connection. The error code returned from executing
\"$cmd\" was: $result.

Try installing the $packageName Perl package manually.
   
DONE
      exit($EXIT_NEED_PERL_PACKAGE);
    }
  }
}

# taken from ACBLmerge.pl
sub monthNum {
  # Return number of month.
  my ($monthName) = @_;
  my %monthNumMap = (January => 1, February => 2, March => 3, April => 4, 
		  May => 5, June => 6, July => 7, August => 8, September => 9,
		  October => 10, November => 11, December => 12);
  return $monthNumMap{$monthName};
}


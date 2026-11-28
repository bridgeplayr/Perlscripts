#!/usr/bin/perl -w
#
# Read a BBO club TCG results file(s), optionally extracting the HR to
# - create a PBN file, if archived results without hand records
# - Create json file(s) with game results.  
# - Make minor edits to the html, changing the filename to adhere to the ACBL
#   	file naming conventions (YYMMDD[MAEL][section].html)
# - Modify broken links Redz, Nite, non-existent club logo png file, PBN, PDF,
# 	  CGTutorials, FAQ, ContactUs.
# - Add table-markers.
# - Replace LoTT entries.
# - Replace Par contract entries.
# - Replace incorrect award 'Reason' and strat rank assignments.
# - Add Lead-solver pop-up
#
# Version History:
# 1/11/2026  Modified section that handled the "EVENT" table.  Added s/// to
# 					 eliminate "N/S" for ONEWINNER movement, plus substituted $sectionName 
# 					 for the section letter.  This won't change section A, but will change 
# 					 section B, if it exists.
#
# 6/30/2026  Removed award verification.  Removed reading URL; sub getcontent; sub findGame;
# 					 Now extracting $ACBLEvent from the filename instead of reading
# 					 the TCG list of games https://tcgcloud.bridgefinesse.com/ClubWebHost/277004/
#						 Assume default $ACBLGameRating = "Online Club Rating Point" and inquire of
#						 the user if it isn't ...
#
#	8/20/2026  Add a call to script UpdateDBOLE.pl <json> after processing the TCG HTM file.
#						 [DELETED]: Add manual calc for award "Online Popup" => 2/3 Blk, 1/3 Silver.
#
#	8/21-23/2026	 Insert an examination of the ACBL xml file, extracting event info:
#							- Concurrent limited table count, if exists
#							- capture event rating#
#							- capture pid->awards from .xml file, and verify/modify TCG awards
#							- capture nPairs; nTables = ceil(nPairs/2)
#
#							Insert a DETOUR preview of the TCG .html file, extracting event info:
#							-	isOpen Open/Ltd ? from strat[0] MP LIMITS
#							- sectionname = A or B from isOpen
#							- game description
#							- nTables from summing /PAIRS IN STRAT A=/ for both NS and EW pairs
#									then divide by 2 (ceil). Used for BonusTables when no xml file, 
#									when sectionname eq B
#
# 11/22/2026  Added ftp credentials' retrieval from config.pl instead of
# embedding them.  This allows this script to be safely added to my PS repo.
# Modified DBI->connect to add ', mysql_ssl  => 1' to the option hash.


use Getopt::Std;
#
# readURL open and read a URL
use LWP::UserAgent;
use HTTP::Request;
use HTTP::Response;
use URI::Heuristic;
use POSIX;  # implements 'floor' and 'ceil' functions
# operate as an ftp client
use Net::FTP ;
use File::Basename;
use Cwd 'abs_path';
use XML::Simple;
use File::Glob ':bsd_glob';
use Date::Calc qw(Day_of_Week);
# use Time::Piece; # find DOW from $date
use MyFTP; # for lcd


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
my $EXIT_MDB_READ_ERR         = -17;
my $EXIT_NOT_GAMEFILE         = -19;
my $EXIT_MULTIPLE_EVENTS      = -20;
my $EXIT_7ZIP_ERROR           = -21;
my $EXIT_NEED_32_BIT_PERL_ERR = -22;

(my $bname = $0)      =~ s/.*[\\\/]//;
(my $SCRIPTPATH = $0) =~ s/[^\\\/]*$//;

$rating = 'Regular'; # default in TCG .htm file

my %ratingName; # translate XML <EVENT_RATING> ->#<- </EVENT_RATING> to string
$ratingName{68} = 'Silver Linings Week';
$ratingName{69} = 'Club Appreciation Week';
$ratingName{70} = 'Stardust Week';
$ratingName{72} = 'Education Foundation Game';
$ratingName{73} = 'Charity Week';
$ratingName{74} = 'Online NAP';
$ratingName{75} = 'Online Grass Roots';
$ratingName{77} = 'Online International Fund';
$ratingName{78} = 'Online Junior Fund';
$ratingName{81} = 'Special NABC Fundraising';
$ratingName{83} = 'Online Popup';
$ratingName{86} = 'Online Double Black';
$ratingName{87} = 'Online Club Rating Point';
$ratingName{1}  = 'Online Club Point';

# getopts("dpr:b:"); # if '-x' opt is entered, $opt_x is true, else false
getopts("dpr:"); # '-f:' expects a following parameter, so $opt_f value follows '-f'
# $msg = ($opt_p ? '' : "Not ") . "creating/augmenting PBN file\n";
# print $msg if $opt_p ;

$opt_p = 1 ; # on by default
$opt_d = 1 ; # on by default

if ( scalar(@ARGV) == 0 ) {
  
  warn "\n  Missing parameter(s)\n";
  
  warn << "DONE";

  Usage: $bname -p -d -r rating htmlfile(s) 

  htmlfile  : HTML file produced by TCG
    
  Parses each TCG HTML file, and creates a json file for the associated 
  game in the same dir.  

	-p flag to create PBN hand file: YYMMDD[MAE][Section].PBN if it 
	   doesn't exist, and it does exist, adds missing hands  On by default.

	-d flag for diagnostic msgs

	-r Game Rating
DONE

  exit($EXIT_NOT_GAMEFILE);
}

# get ftp & db credentials from $ps/config.pl

die "Environment variable ps is not set\n"
	unless defined $ENV{ps} && length $ENV{ps};

my $config_file = "$ENV{ps}/config.pl";

my $config = do $config_file;

die "Could not read $config_file: $@" if $@;
die "Could not read $config_file: $!" unless defined $config;

my $ftphost  = $config->{ftp_host};
my $ftpuname = $config->{ftp_user};
my $ftppwd   = $config->{ftp_pass};

# Old FTP Perllib does not support lcd cmd!

my $ftp = MyFTP->new({Host  => "$ftphost",
											Debug => 0,}) or die "Can't connect: $@\n";
$ftp->login($ftpuname, $ftppwd) or die "Couldn't login\n";
$ftp->binary(); # necessary for ACx, BWS files, which we don't have ...

my @htmlfiles ;
my $filelist = join ' ',@ARGV;
if ($filelist =~ /\*/ ) { # if a wildcard, glob the files
	@htmlfiles = glob("$filelist");
} else {
	@htmlfiles = @ARGV ;
}

# new 8/21/2026
# scope must include all .html & .xml files
my %tableCount; # $tableCount{$gameid}{section} = # tbls in section - Used for bonustables

my @sortedhtmlfiles = sort @htmlfiles ;

while (@sortedhtmlfiles) {

my $ACBLGameRating = '';
# replacing these next 2 queries by examining the associated xml file, or by
# previewing the .html input file for the rating, open/ltd status, and bonus tables
if (!$opt_r) {
 	print "Enter this game's ACBL 'Rating' after viewing  https://my.acbl.org/club-results/277004\n";
 	my $keyboard = \*STDIN ;
 	$ACBLGameRating = <STDIN>;
} else {
 	$ACBLGameRating = $opt_r ;
}

my $bonusTables;
if (!$opt_b) {
	print "Enter number of tables in a ltd masterpoint game\n";
	my $keyboard = \*STDIN ;
	$bonusTables= <STDIN>;
} else {
	$bonusTables= $opt_b ;
}

	my ($hasOveralls, $gmid); 
	our	$clubpath ; 

	my (%event, %hd, $pairsstr, @boarddata );
	our %pairs ; # make global for easy use in subs
	my ($clubdir, $gameid, $date, $BBOGameNo, $MAE, $hour) ;
	my %thisDeal;
	my ($phd, $winnersPlayersBlock) ;
		 
	my $isOpen ;
	my $isMitchell = 0;
	my $isHowell   = 0;
	my $two_sections = 0; 
	my $bnum = 1 ;
	my $sectionName ;
	my @firstNSpairOpp ; 

	my $htmlf = shift (@sortedhtmlfiles) ;

	# @{ $event{'sections'}} = (); # initialize the array of sections [A,B]

	($clubdir, $gameid, $date, $BBOGameNo, $MAE) = parseFilename($htmlf);
	# $date = 2026-08-25 e.g.
	my ($yyyy, $mm);  # used later when ftp'ing files to club website
	$yyyy = substr($date,0,4);
	$mm		= substr($date,5,2);
	$dd		= substr($date,8,2);

	if ($MAE eq 'x') {
		# my $t = Time::Piece->strptime($date, "%Y-%m-%d");
		my $dow = Day_of_Week($yyyy, $mm, $dd); 
		
		$MAE = ($dow == 1) ? 'E' :
           ($dow == 4) ? 'A' : 'X';
	}
	$gameid  = $gameid . $MAE ;
	$gmid = $gameid ; # save gmid for PDF & PBN files (omits section)

#debug
print "\ngmid=$gameid, date=$date, BBOid=$BBOGameNo\n";

	##############################################################################
	#
	# open and parse the associated xmlfile to glean some event info as well as 
	# awards, just in case TCG didn't subdivide into muliple-colored awards
	#
	##############################################################################

	my $xml; # struct
	my $xmlf = "*$BBOGameNo*.xml";
	my ($xmlfile) = glob($xmlf); # hope returns no more than 1!
	my $needDetour 		= 0;
	my $xmlratingnum  = 0;

	if (defined $xmlfile) { # acquire event info
		# Load and parse XML
		$xml = XML::Simple->new(ForceArray => 1)->XMLin($xmlfile);
		my $nPairs;							

		# Loop over events
		foreach my $event (@{ $xml->{EVENT} }) {

			$event{description} 		= $event->{EVENT_DESCRIPTION}[0];
			$TCGDescription 				= $event->{EVENT_DESCRIPTION}[0];
			$xmlratingnum						= $event->{EVENT_RATING}[0]; #87=Club; 83=Popup; 74=NAP
			$ACBLGameRating 				= $ratingName{$xmlratingnum} if ! $ACBLGameRating; 
			$bonusTables 						= $event->{ACBL_CONCURRENT_LIMITED_TABLES}[0] // 0;
			$tableCount{$gameid}{B} = $bonusTables; 
			$nPairs									= $event->{PAIRS}[0];
			my $stratstruct					= $event->{STRATIFICATION}[0];
			# highest strat mp limit
			my $Ulimit 							= $stratstruct->{STRATS}[0]->{STRAT}[0]->{UPPER_LIMIT}[0];
			if ( $Ulimit == 0 ) { # xml data
				$sectionName = 'A';
				$event{mplimits}[0]			= 'None'; # .html vs .xml 'open' strat designation
				$isOpen = 1;
			} else {
				$sectionName = 'B';
				$event{mplimits}[0]			= $Ulimit;
				$isOpen = 0;
			}
			$event{rating} = $ACBLGameRating;
			${$event{'sections'}}[0] 	= $sectionName ;

		}
		#debug
		print "\tSectn:$sectionName rating#=$xmlratingnum => $ACBLGameRating; tables=",
					ceil($nPairs/2),
					"; XMLbonus=$bonusTables\n"; 

	} else { # if no xml, gotta acquire event info in the Detour via the htmlfile preview
		$needDetour = 1;
		print "no xmlfile found.  Taking Detour\n";

		###########
		# !!Detour!!
		# open the TCG results file to get rating, open/ltd + bonusTables if sectn=B
		# which helps only if you're processing both open+ltd together
		###########
		my $tblcnt = 0; # need local version, so we can add NS+EW pairs
		open (RESULTS, "$htmlf") or die "$htmlf: $!\n";
		while (<RESULTS>) {
			if ( /MP LIMITS[>&gt;]*\s*(\w+)\/?(\d*)\/?(\d*)\s+\|(.*)$/ ) {
				my $Ulimit = $1 ;
				if ( $Ulimit =~ /None/i ) { 
					$sectionName = 'A';
					$isOpen = 1;
				} else {
					$sectionName = 'B';
					$isOpen = 0;
				}
			}
			if ( m|<title>(20.*?)<\/title| ) {
				$event{description} = $1;
				$TCGDescription = $1;
			}
			if ( m/PAIRS IN STRAT A=(\d+)/ ) {
				$tblcnt += $1; # accumulate NW + EW pairs
			}
			# must add this because we have no xml file to read and 
			# no $opt_r provided
			if ( !$opt_r && m/\|RATING&gt;(\w+)\|/ ) {
				$ACBLGameRating= $1;
			}
		}
		${$event{'sections'}}[0] = $sectionName ;
		$tableCount{$gameid}{$sectionName} = $tblcnt/2;
		close RESULTS ;
		###########
		# !! End Detour!!
		###########

#debug
		# prints only if no xmlfile found
		print "\thtmlbonus=$tableCount{$gameid}{$sectionName}; Open/Ltd=$isOpen; section=${$event{'sections'}}[0]\n" ;

	}
	# next if $gameid eq "200802A" ; # combined two open sections game not comprehended by this program

	# N.B. final Corvallis BBO game was 2021-07-05, so don't process any Corvalis results 
	# after that - they are F2F games, and have already been processed manually!
	next if ($clubdir =~ /Corvallis_results/ and substr($gameid,0,6) > 210705) ;

	($clubpath) = $htmlf =~ /(.*?\w+_results\\\d+\\\d+\\)/ ;
	$clubpath = "" if (! $clubpath) ; # case where no path is provided with the fn
	$htmlfn = $htmlf ;
	$htmlfn =~ s/.*?\w+_results\\\d+\\\d+\\// ;
	# print STDERR "\n\tProcessing TCG online game #$BBOGameNo results file $htmlfn\n\tdate $date gameId $gameid MAE $MAE\n";

	# print "\tProcessing TCG $TCGDescription online game on $date #$BBOGameNo results file $htmlfn\n";
	print "\tProcessing TCG online game on $date #$BBOGameNo results file $htmlfn\n";


	my $specialFactor = 1.5  if $gameid le '210630E' ; # before 6/30/2021
	$specialFactor = 1.25 if $gameid ge '210701A' and $gameid lt '220101A' ; # after 7/1/2021 and before 1/1/2022
	$specialFactor = 1.0  if $gameid ge '220101A' ; # after 1/1/2022

	# These special games override the above "Club Rating Point" assignment
	$specialFactor = 2.0  if $TCGDescription =~ /NAP/i or $TCGDescription =~ /stardust/i or $TCGDescription =~ /special/i;
	$specialFactor = 1.5  if $TCGDescription =~ /silver/i ;

	# misc json event hash keys with constant value
	$event{'scoring'}  = 'Matchpoints';
	$event{'gametype'} = 'pairs';
	$event{'director'} = 'BBO';
	$event{'hasPct'} = 1;
	# $event{'hasOverallRanks'} = 0;
	$event{'isMultiSession'} = 0;
	$event{'finalAwards'} = 1;
	$event{'sanction'} = '';

	my $PBNfound = 0 ;
  $isMitchell = 0;
  $isHowell   = 0;
	$pairsstr = ''; 
	$winnersPlayersBlock = '';

#	if ($needDetour) {
		###########
		# !!Detour!!
		# open the TCG results file to get open/ltd + bonusTables if sectn=B
		# which helps only if you're processing both open+ltd together
		###########
		#		my $tblcnt = 0; # need local version, so we can add NS+EW pairs
		#		open (RESULTS, "$htmlf") or die "$htmlf: $!\n";
		#	while (<RESULTS>) {
		#	if ( /MP LIMITS[>&gt;]*\s*(\w+)\/?(\d*)\/?(\d*)\s+\|(.*)$/ ) {
		#		my $Ulimit = $1 ;
		#		if ( $Ulimit =~ /None/i ) { 
		#			$sectionName = 'A';
		#			$isOpen = 1;
		#		} else {
		#			$sectionName = 'B';
		#			$isOpen = 0;
		#		}
		#	}
		#	if ( m|<title>(20.*?)<\/title| ) {
		#		$event{description} = $1;
		#		$TCGDescription = $1;
		#	}
		#	if ( m/PAIRS IN STRAT A=(\d+)/ ) {
		#		$tblcnt += $1; # accumulate NW + EW pairs
		#	}
		#}
		#${$event{'sections'}}[0] = $sectionName ;
		#$tableCount{$gameid}{$sectionName} = $tblcnt/2;
		#close RESULTS ;
		###########
		# !! End Detour!!
		###########

#debug
		# prints only if no xmlfile found
		#print "\thtmlbonus=$tableCount{$gameid}{$sectionName}; Open/Ltd=$isOpen; section=${$event{'sections'}}[0]\n" ; 

		#} #  End Detour

#	following is valid when the xml file specified the bonus table count
#							OR
# if sectn B html is processed BEFORE sctn A html, which is almost always the case, 
# since they start first.
	print "\t\tBonusTables=$bonusTables Sectn:$sectionName rating:$ACBLGameRating\n"; 

#debug
#next;

	%hd = ();
	@boarddata = ();
	$gameid .= $sectionName ;

	###########
	###########  FROM THIS POINT ON --> $gameid <-- has the section appended   ##################################
	###########

	$event{'GameId'} = $gameid;

	# Build the output filename
	my $ACBLresultfn = $clubpath . $gameid . '.HTM' ;
	# usually "H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\$club_results\\yyyy\\mm\\" .


	open (RESULTS, "$htmlf") or die "$htmlf: $!\n";
  open (ACBLRESULTS, ">$ACBLresultfn") or die "$ACBLresultfn : $!\n";

	print "\n\tProducing output file $ACBLresultfn\n";

	my $pbnf    = $clubpath . $gmid .   '.pbn' ;
	
	my $dmfname = $clubpath . $gameid . '.json' ;

	my $HCPdata ; # list of HCP by hand, for each bd, inserted into js func with same name


	# Are we reading hands from PBN file, or gathering hands as-we-go?

	# Regardless of opt_p, search for a PBN file for this game. If it has
	# non-zero length then this may be a second pass of 2-section game where we
	# are creating the PBN file, and the PBN for section A has been created.
	# debug
	if (-s $pbnf) {
    $PBNfound++ ;
	  print "\n\tReading PBN file $pbnf\n";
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
	
					printf "Performing double dummy analysis for %d boards. " .
					"(may take a minute or so)\n", scalar(keys %$phd);
				}
				if ($^O eq 'MSWin32' || $^O eq 'darwin') {
					$phd = invokeDDsolver($phd);
				}
			}
			$HCPdata = buildHCPdataString($phd);
			%hd = %$phd;
		}
  } else {
		warn "\tPBN file $pbnf not found.\n\tCreating it.\n";
	}

	if ($opt_p) { # create hands on-the-fly
		# Beware of overwriting a hand file when there are 2 sections, each of
		# which may have played a different number of hands, because depending on
		# which section is read last, you may overwrite a file with the greater
		# number of deals with a file with a smaller number of deals.  So check if
		# the hand file already exists.  
		# If not exists, open "write" (>).  
		# If file existed, open with "append to" (>>) and, when reading section B deals,
		# suppress writing a deal that exists already in the %hd hash.  Write only if
		# it's a new deal.

		if ($PBNfound) {
	    open (PBN, ">>$pbnf") or die "$pbnf: $!\n";
			# print STDERR "\n\tAppending to PBN file $pbnf\n";
		} else {
	    open (PBN, ">$pbnf") or die "$pbnf: $!\n";
	    print "\n\tProducing PBN file $pbnf\n";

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


	######################################################################################
	#
	#	Read the .htm(l) file, and parse section by section
	#	Regurgitate line by line, sometimes with modifications, sometimes with major 
	#		insertions. E.g. lead analysis, enhanced Makeable contracts table, enhanced recap 
	#		table, corrected Winners table, corrected "Place" for awards, added split award
	#		when appropriate.
	#
	# Also glean information necessary to create the json file description of the game, 
	#
	# After making a change, decide whether to pass the line through, or to replace it.  
	# Replacing means 		edit 		print ACBLRESULTS 	next;
	# whereas, if you are simply gleaning, be sure the line gets printed
	# to ACBLRESULTS [print ACBLRESULTS; ] before you go to the 'next;'
	#
	######################################################################################
	
	while (<RESULTS>) {

		# 6/15/23 For unknown reasons, TCG changed suit designators from
		# literal to hex values: &spades --> &9824; &hearts --> &9829 ...
		# Argh!!
		s/&#9824;/&spades;/g ;
		s/&#9829;/&hearts;/g ;
		s/&#9830;/&diams;/g ;
		s/&#9827;/&clubs;/g ;
		# At the same time, TCG also changed file src locations from, e.g. 
		# src="https://netdna.bootstrapcdn.com/twitter-bootstrap/2.2.2/css/bootstrap.no-icons.min.css" 
		# 	to 
		# src="2023-06-15%20%2347061%20Mid-Valley%20Open%20Thur%201%2000_files/bootstrap.no-icons.min.css", which is incorrectly interpolated
		# Even more Argh!! since these must be replaced one-by-one.
		
		s/href="20.*?bootstrap.no-icons/href="https:\/\/netdna\.bootstrapcdn\.com\/twitter-bootstrap\/2\.2\.2\/css\/bootstrap\.no-icons/;
		s/href="20.*?font-awesome/href="https:\/\/netdna\.bootstrapcdn\.com\/font-awesome/;
		s/src="20.*?analytics\.js/src="https:\/\/www\.google-analytics\.com\/analytics\.js/;
		s/src="20.*?jquery\.min\.js/src="https:\/\/code\.jquery\.com\/jquery\.min\.js/;
		s/src="20.*?bootstrap\.min/src="https:\/\/netdna\.bootstrapcdn\.com\/twitter-bootstrap\/2\.2\.2\/js\/bootstrap\.min/;
		s/src="20.*?jquery\.data/src="https:\/\/cdn\.datatables\.net\/1\.10\.16\/js\/jquery\.data/;
		s/src="20.*?DT_bootstrap\.js/src="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/dataTables\/DT_bootstrap\.js/;
		s/href="20.*?DT_bootstrap\.css/href="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/dataTables\/DT_bootstrap\.css/;
		s/href="20.*?custom\.css/href="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/css\/custom\.css/;
		s/href="20.*?print\.css/href="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/css\/print\.css/;
		s/src="20.*?custom\.js/src="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/js\/custom\.js/;
		s/src="20.*?overlock\.js/src="https:\/\/use\.edgefonts\.net\/overlock\.js/;
		s/src="20.*?bootstrap-datepicker\.js/src="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/bootstrap-datepicker\/bootstrap-datepicker\.js/;
		s/href="20.*?datepicker\.css/href="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/bootstrap-datepicker\/datepicker\.css/;
		s/src="20.*?jquery\.cookie\.js/src="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/jquery-cookie\/jquery\.cookie\.js/;
		s/src="20.*?purl\.js/src="https:\/\/tcgcloud\.bridgefinesse\.com\/assets\/vendor\/jQuery-URL-Parser\/purl\.js/;

		# in banner
		s/src="20.*?LearningPoints/src="https:\/\/TCGCloud\.BridgeFinesse\.com\/images\/LearningPoints/;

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
        next;  # don't fall thru to the print ACBLRESULTS
      } else { # discard original css for .tablecloth
				next;  # skip any line not matching /green/
			} 
		} # end range  /\.tablecloth/ ... /green/ 

		s/<img\s+src=.*?ClubLogos.*?>//i; # remove non-existent image

		# replace func recap, add func playernameLookup, func options
		if ( /function recap/ .. /d\.close/ ) {
			if (/d\.close/) {
				my $nextline = <RESULTS>; # advance file ptr 1 line to 
				my $TCGfuncs = $SCRIPTPATH . 'TCGinclude.js';
				insertFile($TCGfuncs);
				next; # do not fall thru to print ACBLRESULTS 
			} else  { 
				next; # discard each $_ line
      } 
		}

		$phd = \%hd;

    # replace makeable contracts
		# ddmakeshand requires 'gibdd' hash in %hd.  If not there, call
		# invokeDDsolver
		# fingers crossed that we have the correct $bnum ...
		if ( /class=\"DDmakes/ .. /<\/table>/ ) { 
			if (/class=\"DDmakes/ ) {
				if ($phd->{$bnum}{'gibdd'} ) {
					my $ddmakes = ddmakeshand($hd{$bnum});
					print ACBLRESULTS $ddmakes;
				} else {
					warn "\t\tmakeable contracts gibdd not found for bd $bnum \n";
				}
			}
			next; # don't print any of the original lines
		}

    # replace LoTT par scores and par Contracts
		if ( /\"lott_par_copyaids/ ) { 
			if (! $phd->{$bnum}) {
				warn "\t\tLott table not added - $bnum not found \%hd\n";
			} else {
				my ($dealer, $vul) = dealerVul($bnum);

				($phd->{$bnum}{'totalTricks'}, $phd->{$bnum}{'totalTrumps'}) = 
					LoTTstats($hd{$bnum}{'west'}, $hd{$bnum}{'north'}, 
										$hd{$bnum}{'east'}, $hd{$bnum}{'south'}, $hd{$bnum}{'gibdd'});

				($phd->{$bnum}{'parNS'}, $phd->{$bnum}{'parEW'}, $phd->{$bnum}{'parHTML'},
				 $phd->{$bnum}{'parContracts'}) = par($phd->{$bnum}, $vul);

				my $lottadj = $hd{$bnum}{'totalTricks'} - $hd{$bnum}{'totalTrumps'};

				print ACBLRESULTS ; # print the matching line, then add ...
				print ACBLRESULTS '    <td>', 'LoTT: ', $hd{$bnum}{'totalTricks'}, ' - ', $hd{$bnum}{'totalTrumps'},
				' = ', ($lottadj > 0 ? '+' : ''), $lottadj, '<br>'; 

				print ACBLRESULTS $hd{$bnum}{'parHTML'}, '</td>', "\n";
				my $removethisline = <RESULTS>;
				next ; # avoid printing again
			}
		}

		# Comment the non-existent 277004.png link and replace it with the club
		# name and some extra lines
		# if ( /ClubLogos\/production\/277004/ ) 
		if ( /277004\.png.*?> - (.*?) - (.*?)<\/h2>/ ) {
			my $tod = $1 ; my $today = $2 ;
			if ($tod eq 'Redz') { $tod = 'Redz - (Aft)<br>' ; }
			if ($tod eq 'Nite') { $tod = 'Nite - (Eve)<br>' ; }
			chomp;
			my $line = $_ ;
			print ACBLRESULTS "<!-- ",$line," --->\n";
			# $line =~ s/<img src=https:\/\/s3\.amazonaws\.com\/cdn\.acbl\.org\/ClubLogos\/production\/277004\.png width="200">/<br>Corvallis Mid-Valley Bridge Club/;
			# $line =~ s/Redz -/Redz (Aft)<br>/i;
			# $line =~ s/Nite -/Nite (Eve)<br>/i;
			$line = "<center><h2><br>Corvallis Mid-Valley Bridge Club - $tod$today<\/h2><\/center>" ;
			print ACBLRESULTS "$line\n";
			next ; # avoid printing again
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

    # display logo but fix link '/'
		if ( /CGLogoSmallWhite\.png/ ) { 
			print ACBLRESULTS 
"              <li><a href=\"https:\/\/TCGCloud.BridgeFinesse.com\"><img src=\"https:\/\/TCGCloud.BridgeFinesse.com\/CGLogoSmallWhite.png\" alt=\"The Common Game Home\" width=\"167\" height=\"83\"><\/a><\/li>\n";
      my $nextline = <RESULTS>; # discard this line
			next ; # don't fall thru
		}

		# add space after Welcome to 
		if ( /Welcome to The/ ) {
			# print ACBLRESULTS "				<h2><br>Welcome to The Common Game</h2>\n";
			print ACBLRESULTS "				<h2>Welcome to The Common Game</h2>\n";
			next ; # avoid printing again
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
			next ; # avoid printing again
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
			next ; # avoid printing again
		}


		######################### Event info capture ##############################

	  # EVENT db columns
	  # GameId, 	club, 		datestr, event, 	scoring, session, 
	  # gametype, rating, 	section, movement, rounds, 
	  # director, nstrats, strats,   max_mp1, 	max_mp2, 
	  # max_mp3, 	top, 			clubnum, sanction

		# if ( /EVENT[>&gt;]*\s+([-:#\w\s.]+)\s*\|/ ) { # fails when "%" is in the event name
		if   ( /EVENT[>&gt;]*\s+([^|]+)\s*\|/ ) { # match everything between "EVENT> " and first "|"
			$event{'event'} = $1;
			$event{'event'} =~ s/\s*$//; # trim trailing spaces
			$event{'event'} =~ s/^\s*//; # trim leading spaces
			my @eventSession = split / /,$event{'event'} ; #6218 Mid-Valley Open Thurs 3:00
	    $event{'session'} = shift @eventSession ; #6138
			# $event{'event'} = join ' ', @eventSession ;
			$event{'event'} =~ s/\s*$//; # trim trailing spaces
			# new addition - add special game designation to 'event'
			# $event{'event'} .= " $TCGDescription" ;
			# s/SECTION[&gt;]\s*\w/SECTION> $sectionName/ ; # Replace 'A' with 'B' for section B;

			# Normalize the HTML entity
			s/SECTION&gt;/SECTION>/;

			# Replace the section letter
			s/SECTION>\s*\w/SECTION> $sectionName/;

			# Remove " N-S" if not Mitchell
			s/\s+N-S// unless $isMitchell;
		}

	  if ( /DATE[>&gt;]*\s+\w+?day, (.*?) \|CLUB NO\.[>&gt;]*\s*(\d+)\s+?\|/ ) {
	    $event{'datestr'} = $1;
	    $event{'clubnum'} = $2;
	  }

		if ( /MP LIMITS[>&gt;]*\s*(\w+)\/?(\d*)\/?(\d*)\s+\|(.*)$/ ) {
			$event{'mplimits'}[0] = $1 ;
			$event{'mplimits'}[1] = $2 if (defined $2 && $2 ne '');
			$event{'mplimits'}[2] = $3 if (defined $3 && $3 ne '');
			$event{'club'}    = $4 ;

			my $Awardratingstr = '' ;
			my $desc      = '' ;
			foreach $ulimit (@{$event{'mplimits'}} ) {
				if (   $ulimit =~ /None/i ) { $Awardratingstr .= "100%, " ;}
				elsif ($ulimit >=300 )      { $Awardratingstr .=  "80%, " ;}
				elsif ($ulimit >=200 )      { $Awardratingstr .=  "70%, " ;}
				elsif ($ulimit >= 50 )      { $Awardratingstr .=  "60%, " ;}
				elsif ($ulimit >= 20 )      { $Awardratingstr .=  "50%, " ;}
				elsif ($ulimit >= 10 )      { $Awardratingstr .=  "40%, " ;}
				else                        { $Awardratingstr .=  "30%, " ;}
			}
			$Awardratingstr =~ s/, $// ; # remove trailing comma & space

			$desc = 'Open' ; # no change related to strats

			# assemble the rating description
			# $event{'rating'}  = "$TCGDescription" ; # obsolete 8/23/2026
		  $event{'rating'}  = $ACBLGameRating; # new
		  $event{'rating'}  .= " ($Awardratingstr $desc)" if $ACBLGameRating =~ /Club Rating/i;

			# assemble the rating description, e.g.
#			.....................|RATING>Club Masterpoint (50%, 30% Open)|..................
#			------------,-------- ,-------------------------,--------- ---------------------
#			AVE>    6.0 |TOP>   1 |MP LIMITS>100/5          |CLUB>Corvallis Duplicate Bridg
			

			# identify the type of game - open or limited
			if ( ! $isOpen ) { # rebrand this game as a B section
				print "\t\tReplacing A pairids with B pairids if necessary.\n";
				$sectionName = 'B';
				${$event{'sections'}}[0] = $sectionName ;
				$gameid =~ s/A$/B/ ;
				# $gameidB = $gameid ;
				foreach my $pid (sort bypid keys %pairs) {
					next if $pid =~ /^B/ ; # already converted to section B pids?
					my $Bpid = $pid ;
					$Bpid =~ s/A/B/ ;
					$pairs{$Bpid} = $pairs{$pid};
					delete $pairs{$pid};
				}
			}
		  if ( $event{'mplimits'}[2] ) {
		    $event{'nstrats'} = 3 ;
		    $event{'strats'} = 'ABC' ;
		  } elsif ( $event{'mplimits'}[1] ) {
		    $event{'nstrats'} = 2 ;
		    $event{'strats'} = 'AB' ;
		  } else {
		    $event{'nstrats'} = 1 ;
		    $event{'strats'} = 'A' ;
		  }
		}

		if (/No Name/ .. /Totals/) {
			my $line = $_ ;
			my ($award, $reason);

			if ($line =~ /recap/) {
				my $separatorCount = $line =~ s/\|/|/g; # return is number of matches if g option (instead of true/false, like m// returns)
				$hasOveralls = $separatorCount == 2 ? 1 : 0 ;
			}

			if ($hasOveralls) {

				$matchstring =
 "recap\\('(\\w+)'.*?show\\(([~&:\\s\\w]*),.*?show\\(([~&:\\s\\w]*),.*?span>\\s+(\\w)\\s+([\/.\\d]+)\\s*([\/.\\d]*)\\s*([\/.\\d]*)\\s*\\|\\s+([\/.\\d]+)\\s*([\/.\\d]*)\\s*([\/.\\d]*)\\s*\\|\\s+([.\\d]+)\\s+([.\\d]+)\\s*([.\\d]*)\\(?(\\w*)\\)?";

			} else { # section only awards

			$matchstring =
 "recap\\('(\\w+)'.*?show\\(([~&:\\s\\w]*),.*?show\\(([~&:\\s\\w]*),.*?span>\\s+(\\w)\\s+([\/.\\d]+)\\s*([\/.\\d]*)\\s*([\/.\\d]*)\\s*\\|\\s+([.\\d]+)\\s+([.\\d]+)\\s*([.\\d]*)\\(?(\\w*)\\)?";
			}

			if (/$matchstring/) {
				# save all captured matches before they get smushed by the following s/// instructions
				$pairid = $1;
				$pnum1  = $2; # watch for BBO players with non-numeric "pnum"
				$pnum2  = $3; #         "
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
				if (!$award) {
					$award = '' ;
				 	$reason = '' ;
				}

				$pairid =~ s/A/B/ if $sectionName eq 'B'; # hosed if more than two sections!!
				if ($isHowell) {
					$pairid =~ s/NS// ; # excise 'NS' 'A9NS'->'A9'
				}
				$pairid =~ s/NS/N/ ; # occasional screwup for Mitchell pairs
				$pairid =~ s/EW/E/ ; # occasional screwup for Mitchell pairs

				$pairs{$pairid}{'pnum1'} = $pnum1 ;
				$pairs{$pairid}{'pnum2'} = $pnum2 ;

				$pairs{$pairid}{'Flt'}    = defined $flt   ? $flt : '?' ; 
				$pairs{$pairid}{'Rnk1S'}  = $rnk1s;
				$pairs{$pairid}{'Rnk2S'}  = defined $rnk2s ? $rnk2s : '';
				$pairs{$pairid}{'Rnk3S'}  = defined $rnk3s ? $rnk3s : '';
				$pairs{$pairid}{'Rnk1O'}  = defined $rnk1o ? $rnk1o : '';
				$pairs{$pairid}{'Rnk2O'}  = defined $rnk2o ? $rnk2o : '';
				$pairs{$pairid}{'Rnk3O'}  = defined $rnk3o ? $rnk3o : '';
				$pairs{$pairid}{'Score'}  = $score if defined $score;
				$pairs{$pairid}{'Pct'}    = $pct   if defined $pct;
				# $pairs{$pairid}{'Award1'} = $award if defined $award;
				$pairs{$pairid}{'Awards'} = '';
				$pairs{$pairid}{'Awards'} = $award if defined $award; # ACBLmerge uses 'Awards', then UpdateDB.pl decodes it.

				$pairs{$pairid}{'Reason'} = $reason ; # often incorrect; default 'reason' is usually incorrectly assigned the pair's flt

				if ( $pnum1 !~ /^\d+$/ and $pnum2 !~ /^\d+$/ ) { # inelibible pair if neither has an ACBL player no
					$pairs{$pairid}{'Flt'}   = 'NE' ; 
					$pairs{$pairid}{'Rnk1S'} = 'NE' ; # 'NE' pairs are in strat A by default
					print "\t\npair $pairid is NE\n" ;
				}

			}
			# next ; let this line fall thru to next block for capture
		}

		########################################################################################################
		# Fix rank assignment in Winners list from trailing PLAYER info. Save each
		# line in winnersPlayersBlock until the end, then spit it all out.  Must
		# do this because winners finish is sometimes shown as Yth Y, which is
		# correctable, but only AFTER reading following lines of player info.
		# Sheesh.  C'mon, TCG. 
		if (/class="winnersWrapper/ .. /<\/pre>/ ) { # Winners list + player list enclosure
			$winnersPlayersBlock .= $_ ; # put all these lines in a buffer 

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
				  %NSpids,       %EWpids,       %pids,       @allNSpids,   @allpids );     

			# loners - not NS/EW specific vars

			my (@mplimits, $pmplimits, $pstratlist, $ppairs, @sortedAllRanked)	;
			my $bdsPlayed ;
			my $maxScore  ;
			if ( ! /<\/pre>/ ) {
				next ; # don't let any of these lines get printed; we need to edit the winnersPlayersBlock 
				       # when we get to "</pre>", and only THEN print this block
							 # Also be sure all of the matching blocks for items in this range come BEFORE, since
							 # we are doing a 'next' here.  (If they followed, they'd never find the match!)
			} else {
			  # We are at the last line of the (usually defective) Winner list and pairs block.
			  # Replace 'Yth Y' along the way if necessary

				push @mplimits, @{$event{'mplimits'}} ;
				# Construct @stratlist
				@stratlist = scalar @mplimits == 1 ? ('A') :
				               scalar @mplimits == 2 ? ('A', 'B') :
											   scalar @mplimits == 3 ? ('A', 'B','C') : '?';

				# If Mitchell, separate NS pairs from EW pairs and assign ranking to each pair in each group,
				# but only to the depth of award for their flight.

				# Assign pair counts to each group: $prcnt{$flt} if One Winner, or $NSprcnt{$flt} and $EWprcnt{$flt} if Mitchell
				# Create separate list of NSpids & EWpids if Mitchell
				if ($isMitchell) {

					foreach my $pid (keys %pairs) {
						if ($pid =~ /N/) {
							$flt = $pairs{$pid}{'Flt'} eq 'NE' ? 'A' : $pairs{$pid}{'Flt'} ; # change NE to 'A'
							$NSprcnt{'A'}++ ; # includes 'NE' pairs
							$NSprcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
							$NSprcnt{'C'}++ if ($flt eq 'C') ;
							if ($flt eq 'NE') { $flt = 'A'} ; # put 'NE' pairs in flt 'A'
					    push (@{$NSpids{$flt}}, $pid) ;
					    push (@allNSpids, $pid) ;
							#debug
							# print "NSpairs pid=>flt pairs{$pid} = > Flt = $pairs{$pid}{'Flt'}\n";
						} elsif ($pid =~ /E/) {
							$flt = $pairs{$pid}{'Flt'} eq 'NE' ? 'A' : $pairs{$pid}{'Flt'} ; # change NE to 'A'
							$EWprcnt{'A'}++ ; # includes 'NE' pairs
							$EWprcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
							$EWprcnt{'C'}++ if ($flt eq 'C') ;
							if ($flt eq 'NE') { $flt = 'A'} ; # put 'NE' pairs in flt 'A'
					    push (@{$EWpids{$flt}}, $pid) ;
							# push (@allEWpids, $pid) ; unused
						}
					}

				  # within each strat, sort list of pair_ids by Pct
					foreach my $strat (@stratlist) {
					  @{$NSsortedpids{$strat}} = sort {$pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'}} (@{$NSpids{$strat}} ); # sort descending
					  @{$EWsortedpids{$strat}} = sort {$pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'}} (@{$EWpids{$strat}} ); # sort descending
					}

					# calculate the award list - 
					# If this is an open game (unlimited strat A), add tblcnt from a restricted game if it exists
					# We will always assume open section is 'A', and any restricted section is 'B'.  
					# (May need to rethink that assumption.) 
					# For a Mitchell game, each restricted table adds 1 pair to the strat A NS and EW section, so divide NS/EWpair counts by 2.

          if ($sectionName eq 'A') {
					  if ($bonusTables > 0 ) { 
							# only way to know whether the bonus tables were included in the open game is to compare
							# the award for 1st place.  But can't do that until after the call to calcAwards.  So revisit the xxmyAwards hash
							# after the call to calcAwards
							print "\t\tadding $bonusTables possbile bonus tables from a ltd section to calcAwards\n" if $opt_d ;
					    $NSprcnt{'A'} += $bonusTables ;
					    $EWprcnt{'A'} += $bonusTables ;
						}
					}
					# $specialFactor = 1.0 ;
					$pNSprcnt = \%NSprcnt ;
					$pEWprcnt = \%EWprcnt ;
					$pmplimits = \@mplimits;
					$pstratlist = \@stratlist;
					%NSmyAwards = calcAwards($bd_cntr, $specialFactor, $pNSprcnt, $pstratlist, $pmplimits) ; # %NSmyAwards{'A'}{1} = 1.4 e.g.
					%EWmyAwards = calcAwards($bd_cntr, $specialFactor, $pEWprcnt, $pstratlist, $pmplimits) ; # %EWmyAwards{'B'}{1} = 0.8 e.g.

					# sort all NSpairs irrestpective of strat so that we can see if bonusTables should really be added
			    my @tmpsortedNSpids = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } @allNSpids; # sort descending - includes 'NE' pairs

					# Check whether 1st place award determined by TCG matches myAwards when bonusTables>0
					if ($bonusTables > 0 ) { 
						# How can first place pair earn no award? The director allowed 2 non-ACBL players to play.  They are NE.  12/1/2020
						if (   $pairs{$tmpsortedNSpids[0]}{'Awards'} ) {
							if ( $pairs{$tmpsortedNSpids[0]}{'Awards'} != $NSmyAwards{'A'}{1} ) {
								# remove the bonusTables, and recalculate the awards.  Compare again.
					    	$NSprcnt{'A'} -= $bonusTables ;
								$EWprcnt{'A'} -= $bonusTables ;
								my %tmpNSmyAwards = calcAwards($bd_cntr, $specialFactor, $pNSprcnt, $pstratlist, $pmplimits) ;
								my %tmpEWmyAwards = calcAwards($bd_cntr, $specialFactor, $pEWprcnt, $pstratlist, $pmplimits) ;
								if ($pairs{$tmpsortedNSpids[0]}{'Awards'} == $tmpNSmyAwards{'A'}{1} ) {
									print "\t\tRemoving $bonusTables possbile bonus tables from the ltd section\n" if $opt_d ;
									%NSmyAwards = %tmpNSmyAwards ;
									%EWmyAwards = %tmpEWmyAwards ;
								} else { # restore bonustables
									$NSprcnt{'A'} += $bonusTables ;
									$EWprcnt{'A'} += $bonusTables ;
								}
							}
						} # could recalculate awards comparing second place ($pairs{$tmpsortedNSpids[1]}{'Awards'}) but I'm too lazy
					}

					# How accurately did we calculate the Awards?
					my $ratio=1 ;
					# sanity check for myAwards: compare TCG first place strat A award with the calculated first place strat A award 
					# How can first place pair earn no award? The director allowed 2 non-ACBL players to play.  They are NE.  12/1/2020
					if ( $pairs{$tmpsortedNSpids[0]}{'Awards'} ) {
						if (       $pairs{$tmpsortedNSpids[0]}{'Awards'} != $NSmyAwards{'A'}{1} ) {
							# Tie?
							if ($pairs{$tmpsortedNSpids[0]}{'Awards'} == $pairs{$tmpsortedNSpids[1]}{'Awards'}) {
								print "\tThere is a tie for first.  ok. Nice going ace. Continuing.\n\n";
							} else { 
								$ratio = $pairs{$tmpsortedNSpids[0]}{'Awards'} / $NSmyAwards{'A'}{1} ;
								$ratio = sprintf("%5.2f", $ratio) ;
								$specialFactor = $ratio ; # might be a special game - diff award and depth of award
								print "\n\tMismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
								print "\tStrat A 1st place NS winner is $tmpsortedNSpids[0].  TCG Award is $pairs{$tmpsortedNSpids[0]}{'Awards'}.\n" ;
								print "\tMy calc for 1st place in strat A is $NSmyAwards{'A'}{1}.\n";
								if ($ratio == 2.0 or $ratio == 1.5) {
									print "\tThis seems to be a special extra point award game. Nice going ace. Continuing.\n\n";
								} else {
									print "\tIs this a special game?  What now, genius?\n\n";
								} 
							}
						} else { # matched !
							if ($opt_d) {
							  print "\tYour awards (for first place, anyway), match TCG.  Nice going ace.\n\n";
							}
						}
					}

					# assume 40% depth of award - NB prcnt{'A'} includes 'NE' pairs
					foreach my $flt (@stratlist) {
						# section B boosts the award but NOT the depth of field
						if ($sectionName eq 'A') {
					  	if ($bonusTables > 0 ) { 
								$NSprcnt{'A'} -= $bonusTables ;
								$EWprcnt{'A'} -= $bonusTables ;
								print "\t\tremoving $bonusTables bonus tables from a ltd section for calcAwards - NS pair count=$NSprcnt{'A'}; EW pair count=$EWprcnt{'A'} \n" if $flt eq 'A' and $opt_d ;
							}
						}

						# Oddball case where unequal number of NS and EW pairs!!  10/05/2020
						$NSdepth{$flt} = sprintf("%2.0f", 0.4 * ($NSprcnt{$flt} >= $EWprcnt{$flt} ? $NSprcnt{$flt} : $EWprcnt{$flt}));
						$EWdepth{$flt} = sprintf("%2.0f", 0.4 * ($EWprcnt{$flt} >= $NSprcnt{$flt} ? $EWprcnt{$flt} : $NSprcnt{$flt}));
						# $NSdepth{$flt} = 6 if ($NSdepth{$flt} > 6 );
						# $EWdepth{$flt} = 6 if ($EWdepth{$flt} > 6 );
						for my $finish (1..$NSdepth{$flt}) {
							push (@{$NSPlaces{$flt}}, $finish); # create a list @NSPlaces{'A'}=[1,2,3,4,5] e.g.
						}
						for my $finish (1..$EWdepth{$flt}) {
							push (@{$EWPlaces{$flt}}, $finish); # create a list @EWPlaces{'A'}=[1,2,3,4,5] e.g.
						}
					}

					if ($opt_d) { # since depth depends on how many pairs in each strat, which might be different 
												# between NS and EW, keep separate NSdepth and EWdepth
						print "\n\tDepth of Award\n";
						foreach my $flt (@stratlist) { 
							if ($flt eq 'A') {
							  print "\t    $flt";
							} else {
							  print "\t $flt";
							}
						}
						print "\n";
						foreach my $flt (@stratlist) { 
							if ($flt eq 'A') {
								print "\tNS $NSdepth{$flt}" ;
							} else {
								print "\t$NSdepth{$flt}" ;
							}
						}
						print "\n";
						foreach my $flt (@stratlist) { 
							if ($flt eq 'A') {
								print "\tEW $EWdepth{$flt}" ;
							} else {
								print "\t$EWdepth{$flt}" ;
							}
						}
						print "\n";
					}

					$pNSPlaces  = \%NSPlaces  ;
					$pEWPlaces  = \%EWPlaces  ;
				  # rank pair_ids by flt, by Pct: $allRanked{$pid}{$flt} = $rankstring [2 or 3/4 or 1/3]
					$pNSsortedpids = \%NSsortedpids;
					$pEWsortedpids = \%EWsortedpids;
					$ppairs = \%pairs ;
				  %NSallRanked = rankPairs  ($pNSPlaces, $pstratlist, $pNSsortedpids, $ppairs) ; # includes 'NE' pairs
				  %EWallRanked = rankPairs  ($pEWPlaces, $pstratlist, $pEWsortedpids, $ppairs) ; # includes 'NE' pairs


					# combine ranked NS & EW pairs into %allRanked hash, then sort by Pct so that we can create
					# the winners list; 
					foreach my $pid (sort bypid keys %NSallRanked) {
						$allRanked{$pid} = $NSallRanked{$pid} ;
					}
					foreach my $pid (sort bypid keys %EWallRanked) {
						$allRanked{$pid} = $EWallRanked{$pid} ;
					}
					@sortedAllRanked = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } keys %allRanked ;

					$psortedAllRanked = \@sortedAllRanked;
					$pNSallRanked = \%NSallRanked ;
					$pEWallRanked = \%EWallRanked ;
					$pNSmyAwards  = \%NSmyAwards  ;
					$pEWmyAwards  = \%EWmyAwards  ;
					($pNSRank, $pNSAwd, $pNSRsn) = rankAwardReason ($pNSallRanked, $psortedAllRanked, $ppairs, $pstratlist, $pNSPlaces, $pNSmyAwards ) ;
					($pEWRank, $pEWAwd, $pEWRsn) = rankAwardReason ($pEWallRanked, $psortedAllRanked, $ppairs, $pstratlist, $pEWPlaces, $pEWmyAwards ) ;

					%NSRank = %{$pNSRank} ;
					%EWRank = %{$pEWRank} ;
					%NSAwd  = %{$pNSAwd} ;
					%EWAwd  = %{$pEWAwd} ;
					%NSRsn  = %{$pNSRsn} ;
					%EWRsn  = %{$pEWRsn} ;

				} # end individual NS and EW pairs loops for Mitchell movement



				else { # Howell - loop through all pairs, assign finish, rank and award plus reason



					# create list of A pids, B pids, C pids >>> @{$pids{$flt}}
					# create count of each list(?) %prcnt{$flt} 
					foreach my $pid (sort bypid keys %pairs ) {
						$flt = $pairs{$pid}{'Flt'} ;
						$prcnt{'A'}++ ; # includes 'NE' pairs
						$prcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
						$prcnt{'C'}++ if ($flt eq 'C') ;
						if ($flt eq 'NE') { $flt = 'A'} ; # put 'NE' pairs in flt 'A'
						push (@{$pids{$flt}}, $pid) ; # pids is a hash of arrays
						push (@allpids, $pid) ; # allpids is everyone 
						#debug
						# print "pairs pid=>flt pairs{$pid} = > Flt = $pairs{$pid}{'Flt'}\n";
					}

				  # within each strat, sort list of pair_ids by Pct; includes 'NE' pairs
					foreach my $strat (@stratlist) {
			      @{$sortedpids{$strat}} = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } (@{$pids{$strat}} ); # sort descending
					}

					# calculate the award list - 
					# If this is an open game (unlimited strat A), add ->tblcnt<- from a restricted game if it exists.
					# (We will always assume open section is 'A', and any restricted section is 'B'.  
					# May need to rethink that assumption.)

					# Even for Howell game, add tables, not pairs .
					# print "sectionName=$sectionName; nPairs=$nPairs{$gameidB} \n";
          if ($sectionName eq 'A') {
					  if ($bonusTables > 0 ) { 
							print "\t\tadding $bonusTables possible bonus tables from a ltd section for calcAwards\n" if $opt_d ;
					    $prcnt{'A'} += $bonusTables ;
						}
					}
					# $specialFactor = 1.0 ; # regular boost in ACBL/BBO games
					$pprcnt = \%prcnt ;
					$pmplimits = \@mplimits;
					$pstratlist = \@stratlist;
					%myAwards = calcAwards($bd_cntr, $specialFactor, $pprcnt, $pstratlist, $pmplimits) ; # %myAwards{'A'}{1} = 1.4 e.g.

					# sort all pairs irrestpective of strat so that we can see if bonusTables should really be added
			    my @tmpsortedpids = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } @allpids; # sort descending - includes 'NE' pairs

					# Check whether 1st place award determined by TCG matches myAwards when bonusTables>0
					if ($bonusTables > 0 ) { 
						# How can first place pair earn no award? The director allowed 2 non-ACBL players to play.  They are NE.  12/1/2020
						if ( $pairs{$tmpsortedpids[0]}{'Awards'} ) {
							if (       $pairs{$tmpsortedpids[0]}{'Awards'} != $myAwards{'A'}{1} ) {
								# remove the bonusTables, and recalculate the awards.  Compare again.
					    	$prcnt{'A'} -= $bonusTables ;
								my %tmpmyAwards = calcAwards($bd_cntr, $specialFactor, $pprcnt, $pstratlist, $pmplimits) ;
								if (     $pairs{$tmpsortedpids[0]}{'Awards'} == $tmpmyAwards{'A'}{1} ) {
									print "\t\tRemoving $bonusTables bonus tables from the ltd section\n" if $opt_d ;
									%myAwards = %tmpmyAwards ;
								} else { # restore bonustables
					    		$prcnt{'A'} += $bonusTables ;
								}
							}
						} # could recalculate awards comparing second place ($pairs{$tmpsortedpids[1]}{'Awards'}) but I'm too lazy
					}

					# How accurately did we calculate the Awards?
					my $ratio=1 ;
					# sanity check for myAwards, compare TCG first place strat A award with the calculated first place strat A award 
					# How can first place pair earn no award? The director allowed 2 NE non-ACBL players to play.  12/1 & 12/24/20 & 11/14/22
					if ( $pairs{$tmpsortedpids[0]}{'Awards'} ) {
						if (       $pairs{$tmpsortedpids[0]}{'Awards'} != $myAwards{'A'}{1} ) {
							# Tie?
							if ($pairs{$tmpsortedpids[0]}{'Awards'} == $pairs{$tmpsortedpids[1]}{'Awards'}) {
								print "\tThere was a tie for first.  ok. Nice going ace. Continuing.\n\n";
							} else { 
								$ratio = $pairs{$tmpsortedpids[0]}{'Awards'} / $myAwards{'A'}{1} ;
								$ratio = sprintf("%5.2f", $ratio) ;
								$specialFactor = $ratio ; # might be a special game - diff award and depth of award
								print "\n\tMismatch between TCG first place award and my calculated award\n\tratio TCG/myAwardcalc = $ratio\n";
								print "\tStrat A 1st place winner is $tmpsortedpids[0].  TCG Award is $pairs{$tmpsortedpids[0]}{'Awards'}.\n" ;
								print "\tMy calc for 1st place in strat A is $myAwards{'A'}{1}.\n";
								if ($ratio == 2.0 or $ratio == 1.5) {
									print "\tThis seems to be a special extra point award game. Nice going ace. Continuing.\n\n";
								} else {
									print "\tIs this a special game?  What now, genius?\n\n";
								}
							}
						} else { # matched !
							if ($opt_d) {
							  print "\tYour awards (for first place, anyway), match TCG.  Nice going ace.\n\n";
							}
						}
					}

					# assume 40% depth of award - NB prcnt{'A'} includes 'NE' pairs
					foreach my $flt (@stratlist) { 
						# section B boosts the award but NOT the depth of field; readjust prcnt
						# if ($sectionName eq 'A') {
							#if ($bonusTables > 0 ) { 
							#	print "\t\tremoving $bonusTables bonus tables from pair count for depth of award calcs - pair count=prcnt{'A'}\n" if $flt eq 'A' and $opt_d ;
							#	$prcnt{'A'} -= $bonusTables ;
							#}
						#}

						$depth{$flt} = sprintf("%2.0f", 0.4 * $prcnt{$flt} );
						# $depth{$flt} = 6 if ($depth{$flt} > 6 );
						for my $finish (1..$depth{$flt}) {
							push (@{$Places{$flt}}, $finish); # create a list @Places{'A'}=[1,2,3,4,5] e.g. first, second, third ...= Rank
						}
					}

					if ($opt_d) {
						print "\n\tDepth of Award\n";
						foreach my $flt (@stratlist) { 
							print "\t $flt";
						}
						print "\n";
						foreach my $flt (@stratlist) { 
							print "\t$depth{$flt}";
						}
						print "\n";
					}

					$pPlaces  = \%Places  ;
				  # rank pair_ids by flt, by Pct: $allRanked{$pid}{$flt} = $rankstring [2 or 3/4 or 1/3]
					$psortedpids = \%sortedpids;
					$ppairs = \%pairs ;
				  %allRanked = rankPairs ($pPlaces, $pstratlist, $psortedpids, $ppairs) ; # includes 'NE' pairs

					# combine ranked pairs into %allRanked hash, then sort by Pct regardless of strat, so that 
					# we can create the winners list; 
					@sortedAllRanked = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } keys %allRanked ;

					$psortedAllRanked = \@sortedAllRanked;
				 	$pallRanked = \%allRanked ;
					$pmyAwards  = \%myAwards  ;
					($pRank, $pAwd, $pRsn) = rankAwardReason ($pallRanked, $psortedAllRanked, $ppairs, $pstratlist, $pPlaces, $pmyAwards ) ;

					%Rank = %{$pRank} ; # $Rank{$pid}{$flt}
					%Awd  = %{$pAwd} ;  # $Awd{$pid}{$flt}
					%Rsn  = %{$pRsn} ;  # $Rsn{$pid}

				} # section loop

				# Having done all this work to determine the correct Rank, and Rsn 
				# (we'll verify the Awd with the ACBL XML Usebio file), now it's time 
				# to update the bogus Ranks and Reason for each pair, as well as add 
				# the pigment of the award if not Blk.
				foreach my $pid (@sortedAllRanked) {

					foreach my $strat (@stratlist) {
						$pairs{$pid}{'Rnk1S'} = $allRanked{$pid}{$strat} if $strat eq 'A' ;
						$pairs{$pid}{'Rnk2S'} = $allRanked{$pid}{$strat} if $strat eq 'B' ;
						$pairs{$pid}{'Rnk3S'} = $allRanked{$pid}{$strat} if $strat eq 'C' ;
					}

					if ($isMitchell) {
						if ($pid =~ /N/) {
							$pairs{$pid}{'Reason'} = $NSRsn{$pid} ;
						} elsif ($pid =~ /E/) {
							$pairs{$pid}{'Reason'} = $EWRsn{$pid} ;
						}
					} else {
						$pairs{$pid}{'Reason'} = $Rsn{$pid} ;
					}

					$awdNoColor = $pairs{$pid}{'Awards'} ;
					next if ! $awdNoColor ;

			############################################################################ 
			# 
			#    Not taking this branch to 'guess' how to a split special game award
			#
			############################################################################ 
			
			# 			each special game requires different manipulation of 'Awards'
			#		if ($TCGDescription =~ /Silver/i ) {
			#			$pairs{$pid}{'NewAwards'} .= " Silver" ;
			#			next ;
			#
			#		} elsif ($TCGDescription =~ /NAP/i ) {
			#			my ($red, $blk);
			#			# $awdNoColor = sprintf("%d",100*$awdNoColor) ; # upscale to an integer
			#			$awdNoColor = int(100*$awdNoColor + 0.5) ; # round properly
			#			if ($awdNoColor % 2) { # non-zero remainder means it's an odd number
			#				$red = ($awdNoColor + 1) / 200 ; # bigger portion is red
			#				$blk = ($awdNoColor - 1) / 200 ; # smaller portion is blk
			#			} else { # an even #
			#				$red = $blk = $awdNoColor / 200 ;
			#			} 
			#			$blk = sprintf ("%4.2f", $blk) ;
			#			$red = sprintf ("%4.2f", $red) ;
			#			#debug
			#			# print "\tOrig awd ",$awdNoColor/100," : red=$red blk=$blk\n";
			#
			#			$pairs{$pid}{'NewAwards'} = "$blk Blk, $red Red" ;
			#			next ;
			# 
			#			# Stardust Games: ACBL Live reports only the black award; TCG reports total 
			#			# award, but provides no breakdown; actual breakdown is 25% gold, 75% blk
			#		} elsif ($TCGDescription =~ /Stardust/i ) {
			#			my $gold = sprintf ("%5.2f", $awdNoColor/4) ;   # 25% of total
			#			my $blk  = sprintf ("%5.2f", 3*$awdNoColor/4) ; # 75% of total
			#			$pairs{$pid}{'NewAwards'} = "$blk Blk, $gold Gold" ;
			#			next ;
			#
			#			# Popup game seems to be 1/3 Silver (ceil), remainder Blk
			#		} elsif ($TCGDescription =~ /Popup/i ) {
			#			# my $silver_raw = $awdNoColor / 3;
			#			my $silver_raw = $awdNoColor * 0.3333333333334;
			#
			#			my $silver = ceil($silver_raw * 100) / 100;
			#			$silver = sprintf("%.2f", $silver);
			#
			#			my $blk = sprintf("%.2f", $awdNoColor - $silver);
			#			$pairs{$pid}{'NewAwards'} = "$blk Blk, $silver Silver" ;
			#		}
			}

				# Acquire ACBL xmlAward and reassign the TCG award: $pairs($pid}{'Awards'}. 

				my $event 				= $xml->{EVENT}[0];
				my $session 			= $event->{SESSION}[0];
				my $section 			= $session->{SECTION}[0];
				my $participants 	= $section->{PARTICIPANTS}[0];
				
				my @xmlpairs 	= extract_pairs_for_section($section); # $xmlpair is an array ref of hashes
				my @sortedXMLpairs = sort {
					$a->{pair_num} <=> $b->{pair_num}
				} @xmlpairs;

				for my $xpair (@sortedXMLpairs) {
					my $xawards	 = $xpair->{awards}; # arrayref

					my $xpairnum = $xpair->{pair_num};
					my $xpairdir = $xpair->{direction};
					my $TCGpid;
					if ($isHowell) { # no dir in pid
						$TCGpid	 = $sectionName . $xpairnum;
					} else { # mitchell, add dir
						$TCGpid	 = $sectionName . $xpairnum . substr($xpairdir,0,1); # dir not in TCG .html - I add it
					}
					next unless @$xawards;
					my $xastrat  = $xpair->{astrat};
					my $first		 = $xawards->[0];	# Black first; other Color is second
					my $second	 = $xawards->[1] if @$xawards > 1;

					# my ($xawdstring, $TCGawdstring, $TCGorigawd);
					my $xawdstring;
					# if only one award, display the value w/o color
					if (@$xawards == 1) {
						# $xawdstring = $xawards->[0]{award} . "($xastrat)"; # 0.95(B)
						$xawdstring = $xawards->[0]{award}; # 0.95 - exclude "xastrat".  Added later as 'reason'
					} elsif (@$xawards > 1) {
						$xawdstring = $xawards->[0]{award} . " $xawards->[0]{color}" . ', ' .
													$xawards->[1]{award} . " $xawards->[1]{color}"; # 0.95Blk, 0.95Red
					}

					# debug
					# print "\tpid=$TCGpid: \n\t\tTCG_orig=  $TCGorigawd\n\t\tTCG_split= $TCGawdstring \n\t\tXML_award= $xawdstring($xastrat) \n";
					$pairs{$TCGpid}{'Awards'} = $xawdstring; # rewrite TCG award with our new award
				}

				foreach my $bnum (sort {$a <=> $b} keys %hd) {
					if ( defined $hd{$bnum}{'results'} ) {
						$bdsPlayed++;
					}
				}
				$maxScore  = $bdsPlayed*$event{'top'} ;

				# If ranking 2 sections where one section is restricted, then all those tables are combined 
				# with the open tables of the open section thus increasing its table count, for purposes of 
				# the open strat ONLY.
				# If only 1 section, if Mitchell, do each section separately, NS then EW section ranking.  
				# If OneWinner, rank all pairs.
				
				# Modify the winnersPlayersBlock
				# Split Block into an array of lines
				# Read each line, reassigning ranking and award 'Reason', including winners list

				my @arrayOfLines = split "\n", $winnersPlayersBlock ;
				my $ln ;
				my ($player1, $player2, $flt, $pct, $origRsn, $awd );
			  my ($newPct, $newAwd, $newOrdinal, $rnk1s, $rnk2s, $rnk3s, $reason, $ordinal ) ;
				my ($pid, $badrnk1s, $badrnk2s, $badrnk3s, $badrsn);

				while (@arrayOfLines) {
					$ln = shift @arrayOfLines ;

					if ( $ln =~ /SITE[>&gt;] BBO|RATING[>&gt;]/ ) { # add the ACBL rating plus movement
						print ACBLRESULTS "SITE&gt; BBO|RATING&gt;$event{'rating'} |MOVEMENT&gt;Barometer:",
							$isHowell ? "ONE WINNER" : "MITCHELL", "\n";
						next ;
					}

					# winners list - when matching 'finish' don't forget to accommodate ties ('/')
					# if ($opt_d) {
					# 	print "\n\t\t  Orig Winners Table          Flt  Rnk1S Rnk2S Rnk3S Pct   Old   >New Reason\n"
					# 		if $ln =~ /winnersWrapper/ ; # write it just once
					# }
					if ($ln=~/<tr> <td><span.*?;">([\w\s.:&-]+)<\/span> - <span.*?;">([\w\s.:&-]+)<\/span>.*?>([\d.]+\s*)<\/td>.*?>([\/\w\s]+)<\/td> <td>([\d.]*) </) {
						$player1 = $1 ; $player2 = $2 ; $pct = $3 ; $origRsn = $4 ; $awd  = $5 ;
						# print "Winners match: $player1 $player2 $pct $origRsn $awd\n";
						
						# Find the pid for each of the winners.
						# (The order of players in the winners list partnership is not always 
						# the same order as in the list of players in the event table!  So to 
						# find the pid of the partnership, search for a match of player1 to 
						# $pairs{$pid}{'player1'} as well as to $pairs{$pid}{'player2'} !  Oof!)
						foreach my $pid (keys %pairs) {
						 	if ( ($pairs{$pid}{'player1'} eq $player1) or ($pairs{$pid}{'player2'} eq $player1) ) {
								$flt   = $pairs{$pid}{'Flt'}; 
						 		$rnk1s = defined $pairs{$pid}{'Rnk1S'} ? $pairs{$pid}{'Rnk1S'} : '' ;
						 		$rnk2s = defined $pairs{$pid}{'Rnk2S'} ? $pairs{$pid}{'Rnk2S'} : '' ;
						 		$rnk3s = defined $pairs{$pid}{'Rnk3S'} ? $pairs{$pid}{'Rnk3S'} : '' ;
								$reason= $pairs{$pid}{'Reason'} ? $pairs{$pid}{'Reason'} : '?' ; # award 
																											# with no reason - sometimes 'NE' involved
								# debug
								# print "\tpid search loop found reason: $reason for pair $pid: $player1 - $player2\n";
								last ;
							}
						}
						
						# The "finish/place" in the winners list should be the rank that 
						# provided the greatest award.  
						# That number must then be converted to an ordinal number.  The 
						# "reason" in the winners block is incorrectly assigned to the players' 
						# flight instead of the "reason" (strat) for the award.  Change "flt" 
						# to "reason".  
						# Change the ordinal finish to the rank corresponding to the 'Reason'.
						#
						# debug
						#if ((defined $reason and $reason =~ /^[ABC]/) and $awd) {
						#	$reason = 'S'.$reason ; # prepend 'S' to newFinish if 'O' not present ;
						#} else { # this pair was listed in the winners block, but didn't belong 
						# there; change reason to '?'
						#	$reason = '?' ;
						#}

						$newOrdinal = '' ;
						if    ($reason =~ /A/) { $newOrdinal = finishToOrdinal($rnk1s) if $rnk1s ; }
						elsif ($reason =~ /B/) { $newOrdinal = finishToOrdinal($rnk2s) if $rnk2s ; }
						elsif ($reason =~ /C/) { $newOrdinal = finishToOrdinal($rnk3s) if $rnk3s ; }

						$newOrdinal = "$newOrdinal $reason" if $reason ;
						$newPct = sprintf ("%5.2f", $pct); # ensure 5 characters: e.g. 56.70 instead of 56.7
						# $newAwd = sprintf ("%4.2f", $awd) if $awd ; # ensure 5 characters: e.g. 0.50 instead of 0.5
						$newAwd = sprintf ("%4.2f", $awd) ; # ensure 5 characters: e.g. 0.50 instead of 0.5

						# override Ordinal, awd & reason if 'NE' pair
						next if $flt =~ /NE/i ; # skip over an 'NE' pair.  They should not be in the winners list.


						# if ($opt_d) {
						# 	printf "%20s - %-20s  %3s %5s %5s %5s   %5.2f %5s>%5s\n", 
						# 				$player1, $player2, $flt, $rnk1s, $rnk2s, $rnk3s, $newPct, $origRsn, $newOrdinal;
						# }
						$ln =~ s/="right">$origRsn<\/td>/="right">$newOrdinal<\/td>/ ;
						$ln =~ s/="right">$pct<\/td>/="right">$newPct<\/td>/ ;
						# $ln =~ s/>$awd <\/td>/>$newAwd <\/td>/ if $newAwd ;
						$ln =~ s/>$awd <\/td>/>$newAwd <\/td>/ ;

						print ACBLRESULTS "$ln\n"; # print modified line
						next ; # avoid printing again
					} 

					# player recap list:
					
					# if ($opt_d) {
					# 	print "\n\tPID  RnkA RnkB RnkC Award     Old>New Rsn\n" if $ln =~ /No Name/ ; # write it once per section
					# }
					if ($ln=~/recap\(\'(\w+)\'.*?<\/span>.*?\s+\|\s+[.\d]*\s*[.\d]*\s*([.\d]*)\(*(\w*)\)*/ ) {
						$pid = $1 ; 
						$awd = $2 ; 
						$badrsn = $3 ;

						# repair pid
						if ($sectionName eq 'B' ) {
							$pid =~ s/A/B/ ;
						}
						if ($isHowell) {
							$pid =~ s/NS// ; # excise stoopid 'NS' 'A9NS'->'A9'
						}
						$pid =~ s/NS/N/ ; # occasional screwup for Mitchell pairs
						$pid =~ s/EW/E/ ; # occasional screwup for Mitchell pairs

						# get correct values
						$rnk1s = (defined $pairs{$pid}{'Rnk1S'} and $pairs{$pid}{'Rnk1S'}) ? $pairs{$pid}{'Rnk1S'} : '.' ;
						$rnk2s = (defined $pairs{$pid}{'Rnk2S'} and $pairs{$pid}{'Rnk2S'}) ? $pairs{$pid}{'Rnk2S'} : '.' ;
						$rnk3s = (defined $pairs{$pid}{'Rnk3S'} and $pairs{$pid}{'Rnk3S'}) ? $pairs{$pid}{'Rnk3S'} : '.' ;
						$reason= (defined $pairs{$pid}{'Reason'} and $pairs{$pid}{'Reason'}) ? $pairs{$pid}{'Reason'} : '' ;

						if ($hasOveralls) {
							$rnk1o = (defined $pairs{$pid}{'Rnk1O'} and $pairs{$pid}{'Rnk1O'}) ? $pairs{$pid}{'Rnk1O'} : '.' ;
							$rnk2o = (defined $pairs{$pid}{'Rnk2O'} and $pairs{$pid}{'Rnk2O'}) ? $pairs{$pid}{'Rnk2O'} : '.' ;
							$rnk3o = (defined $pairs{$pid}{'Rnk3O'} and $pairs{$pid}{'Rnk3O'}) ? $pairs{$pid}{'Rnk3O'} : '.' ;
						}

						$awdwColor = $pairs{$pid}{'Awards'} ; # award with pigment

						# override for 'NE' pair(s)
						if ($pairs{$pid}{'Flt'} eq 'NE' ) {
							$rnk1s     = 'NE' ; 
							$awd       = '' ; 
						}

						my ($bol, $rol, $newrol);

						# Split a pair entry line into beginningOfLine and restOfLine.  
						# Rewrite $bol, and recreate all after - ranks, score, pct, awd/reason
						($bol, $rol) = $ln =~ /(.*?<\/span>.*?<\/span>\s+[ABC]+)(.*$)/ ;

						# stoopid case where award = '' but reason ='A'!
						if ( ! $awd ) { # suppress printing of non-existent award 
							$newrol = sprintf "%4s %5s %5s   | %6.2f%6.2f", 
								$rnk1s, $rnk2s, $rnk3s, $pairs{$pid}{'Score'}, $pairs{$pid}{'Pct'} ;
						} elsif ( $hasOveralls) {
							$newrol = sprintf "%4s %5s %5s   | %-4s  %-4s  %-4s| %6.2f%6.2f  %s\(%s\)", 
								$rnk1o, $rnk2o, $rnk3o, $rnk1s, $rnk2s, $rnk3s, $pairs{$pid}{'Score'}, 
								$pairs{$pid}{'Pct'}, $awdwColor, $reason;
						} else { # no Overalls
						# $newrol = sprintf "%4s %5s %5s   | %6.2f%6.2f  %-6s\(S%s\)",
							$newrol = sprintf "%4s %5s %5s   | %6.2f%6.2f  %5s\(%s\)", 
								$rnk1s, $rnk2s, $rnk3s, $pairs{$pid}{'Score'}, $pairs{$pid}{'Pct'}, 
								$awdwColor, $reason;
						}

						$ln = $bol . $newrol ;
						print ACBLRESULTS "$ln\n"; # print modified line
						next ; # avoid printing again
					}
					print ACBLRESULTS "$ln\n"; # print any unmodified lines
				}
			} # processing winnersPlayersBlock when at first </pre>
		} # end of processing all lines between "winnersWrapper and </pre>
		########################################################################################################
 

		# save the board number for the invokeLeadsolver call
		if (/class="boardnum">(\d+)<\/td>/ ) {
			$bnum = $1;
			if (! $phd->{$bnum}) {
				warn "\t\t$bnum not found in pbn file $pbnf\n";
			}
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

		if (/handviewer/i ) { # line of deal results
			chomp;
			my $result = $_ ; # save $_ since it gets smushed quickly

		  if ($result =~ /PASS\/O/i ) { 
				$result =~ s/PASS\/O  /PASS\/O/ ; # trim 2 spaces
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
			# No contract or OL, so adjust and print and 'next!'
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
				next ; # avoid printing again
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
			#  print "$rol\n$ContractOL\n";
			#  print "\tbnum: $bnum contract: $Contract $madeDown declr: $declr OL: $OLSuit$leadCard\n";
			#}

			if (!$LeadAnalysis{$ContractSuit.$declr} ) { # do analysis only if you haven't done it before
				# print "calling Leadsolver for board $bnum for $Contract $declr\n" if $opt_d ;
				if (! $phd->{$bnum}) {
					warn "leadsolver not invoked - $bnum not found in pbn file $pbnf\n";
					next ;
				}
        my $pleadcardTricks = invokeLeadsolver($bnum, $pdeal, $declr, $Contract);
			  # returns hash where keys = leaders (unique) cards, 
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
		    # Add lower consecutive cards in each suit from leaders hand; those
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
	  } # handviewer

		if (/<pre>/ ) {
			%LeadAnalysis = (); # done analyzing this bnum, reinitialize
			$prestr = '';       # reinitialize
			$prevAnalysis = ''; # reinitialize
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






	  if ( /var top=(\d+)/ ) { # DANGER this matches multiple times; lucky the right one is the last one
			$event{'top'} = $1 ;
			next ;
	  }

		# from func pairdata()
		# PLAYER names always assume section A, but we must sometimes add section
		# B when two separate BBO games for the same club are run at the same
		# time.  This happened occasionally on Mon eve when NewDeal club held an
		# open section and the Corvallis club held a 99er game at the same time.
		# ACBL allowed the games to appear as two sections, awarding more points
		# to both.  Change A->B when that happens, and enter both htm files together
		# on the command line, entering (section A) file first.
		#
		# "A8E","Michael Green","Randy Naef","A8N","...   =  Mitchell
		# "A6NS","Kirk Forkner","Jeanne Krier" = why does Howell need NS?? if Howell, don't need N or E & certainly not 'NS'!
		# but ... that is how TCG names pair ids.
		#
		# test first entry - if 'E', then Mitchell; otherwise remove 'NS'
	  if (/\s+p = \[(.*?)];/ ) { # pair enclosure
			chomp; # remove EOL
			$isMitchell = $isHowell = 0 ;
			$pairsstr = $1;
			my @array = $pairsstr =~ /"(\w\d+\w*)","(.*?)","(.*?)",?/g;
			if ($array[0] =~ /NS/ ) { $isHowell++};  # have only NS pairs; excise 'NS' later
			
			# manipulate pairids to match ACBLmerge and expectations of UpdateDB
			for ($i=0; $i<scalar(@array); $i=$i+3) {
				if ($array[$i] =~ /^B/ ) { 
					$two_sections++;
					@{$event{'sections'}} = ('A', 'B') ;
					# print "Is two section game!\n";
				} # at least sections A & B
			  if ($array[$i] =~ /E/) {  # have EW pairs
					$isMitchell++ ;
					$isHowell = 0 ;
					$array[$i] =~ s/NS$/N/ ; # change 'NS' 'A9NS'->'A9N'
					$array[$i] =~ s/EW$/E/ ; # change 'EW' 'A9EW'->'A9E'
	      };
				$array[$i] =~ s/A/B/ if $sectionName eq 'B'; # hosed if ever more than two sections!!
				if ($isHowell) {
					$array[$i] =~ s/NS$// ; # excise 'NS' 'A9NS'->'A9'
					# $array[$i] =~ s/EW$// ; # excise 'EW' 'B9EW'->'B9' - this should never happen!!!
	      }
			  $pairs{$array[$i]}{'player1'} = $array[$i+1]; 
			  $pairs{$array[$i]}{'player2'} = $array[$i+2];
				# debug
				# if ($opt_d) {
				# 	print "\t$array[$i]: $array[$i+1] - $array[$i+2]\n";
				# }
      }
			next ;
		}

		# Acquire board number
		if (/<td class="boardnum">(\d+)/) {
			$bnum = $1 ;
			if (! $phd->{$bnum}) {
				warn "\t\t$bnum not found in pbn file $pbnf\n";
			}
			# print "\nbd $bnum: ";
		}

		# my $isNewDeal = 0;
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
						print ACBLRESULTS "      </div>\n" ; # eastwrapper
				    next; # avoid duplicating &clubs twice
					}
				}

				my %singlbd ;
				# have all 4 hands in %thisEal{'east'/'west'/'north'/'south'}{'spades'/'hearts'/'diams'/'clubs'} when we get here
				if (/<table class="hcp_makeable">/) { 
          # done filling $thisDeal{$bnum}{[dir]}{[suit]}
				  # if this is a new deal, not already existing in the PBN, add it to
				  # the PBN file below.  Set a flag here that this is a new deal.
				  # Determine whether this is a new deal by testing for the
				  # existence of the $hd{$bnum} hash.
					#if (not defined $hd{$bnum}{'west'} ) {
					#  $isNewDeal++;
					#}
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

					# fill %hd too
				  $hd{$bnum}{'west'}  = $west ;
				  $hd{$bnum}{'north'} = $north ;
				  $hd{$bnum}{'east'}  = $east ;
				  $hd{$bnum}{'south'} = $south ;

					# fill %snglbd too
				  $singlbd{$bnum}{'west'}  = $west ;
				  $singlbd{$bnum}{'north'} = $north ;
				  $singlbd{$bnum}{'east'}  = $east ;
				  $singlbd{$bnum}{'south'} = $south ;

					# somewhat slow calculation of 'gibdd' hash for this single bd
					# invokeDDsolver expects the hash passed to it to have keys {$bnum}.  So
					# create a temp hash with just one key - this $bnum
					my $psinglbd = \%singlbd;
				  # avoid calling DDsolver when you are making the second pass for section B
					# using the same hands, by checking for the existence of $hd{$bnum}{'gibdd'}
					if (not defined $hd{$bnum}{'gibdd'}) {
				    $psinglbd = invokeDDsolver($psinglbd);
						if ( $opt_d ) {
							print "Created 'gibdd' key for hand $bnum = $singlbd{$bnum}{'gibdd'} etc\n";
						}
						$hd{$bnum}{'gibdd'} = $singlbd{$bnum}{'gibdd'} ;
					}

					# very slow calculation of 'gibdd' hash for this bd
					#my $pTHIShd = \%thisDeal;
				  # avoid calling DDsolver when you are making the second pass for section B
					# using the same hands, by checking for the existence of $hd{$bnum}{'gibdd'}
					#if (not defined $hd{$bnum}{'gibdd'}) {
					#  $pTHIShd = invokeDDsolver($pTHIShd);
					#	if ( $opt_d ) {
					#    print "Just Created 'gibdd' for hand $bnum gibdd = $thisDeal{$bnum}{'gibdd'} etc\n";
					#	}
					#}

					# write this deal to the PBN if we didn't start with a PBN file
					if (! $PBNfound) {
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
					  print PBN "\[Scoring \"MP\"]\n" if $bnum == 1 ;
						#print PBN "\[Declarer \"\"]\n" ;
						#print PBN "\[Contract \"\"]\n" ;
						#print PBN "\[Result \"\"]\n" ;
						#print PBN "\[BCFlags \"lf\"]\n" ;
						#print PBN "\[DoubleDummyTricks \"$thisDeal{$bnum}{'gibdd'}\"]\n" ;

            # Include double dummy results
						# my $dd = $hd{$hnum}{'dd'};
						my $dd = $singlbd{$bnum}{'gibdd'};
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
						# but not THIS WAY!!
						# $hd{$bnum} = $thisDeal{$bnum} ;
						%thisDeal = ();
						%singlbd = ();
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
		# TCG Results - no 'round' (because Barometer) & no ETF; calc ; add round count
	  if (/\s+var b=\[$/ ...  /^];/ ) { # deal enclosure
			if ( /var/ ) {
				$bd_cntr = 0 ;
				next;
			}
			if ( /^];/ ) { # end of boarddata array of arrays; count # times first NS pair got a new opp
				$bdsPerRnd = 2 ; # default value of 2 bds/rnd for BBO
				foreach my $bd (2..$bd_cntr-1) { # start with bd #2
					# print "\tBd $bd Opp[bd]=$firstNSpairOpp[$bd]  Opp[bd+1]=$firstNSpairOpp[$bd+1]" ; 
					if ($firstNSpairOpp[$bd+1] and $firstNSpairOpp[$bd] eq $firstNSpairOpp[$bd+1] ) { # not new round if same opp for next bd
						$tmpbdsPerRnd++ ;
					} else {
						$tmpbdsPerRnd = 1 ; # new round if diff opp for next bd; reset tmpbdsPerRnd counter
					}
					$bdsPerRnd = $tmpbdsPerRnd if $tmpbdsPerRnd > $bdsPerRnd ; # in case first NS pair has a NP board
				}
				$event{'rounds'} = $bd_cntr / $bdsPerRnd ; 
				next ; 
			}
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
			$bd_cntr++; # start with 1
			@boarddata = split /,/, $bdresultstr ; # array of array contains 6 x $times_played per board
			# print join ',', @boarddata,"\n";
			# expand the contract/declarer/result - (address case AVE)
			my $nelements = 0+ @boarddata;
			# break the long array @boarddata into 10 element arrays indexed by timePlayed: %hd{$bd}{'results'}[timePlayed][element]
			# if ($opt_d) {
			# 	print "Bd:$bd_cntr";
			# }

			# tracking no of rounds is harder than you might think.  It is NOT "times_played".
			# Count the number of matches played by first NS pair, which, if Mitchell is pair A1 
			# (why strip off 'N' and 'E'??? ) or, if Howell A1NS (why add NS if Howell???)  Sheesh.
			# Count # unique matches played by this first pair.
			# First NS pair is $boarddata[2]; they play EW pair $boarddata[3]; 
			# $firstNSpair = $boarddata[2] if $bd_cntr == 1 ; # first NS for board 1
			# $firstNSpairOpp[$bd_cntr] = $boarddata[3] ; # if $boarddata[2] eq $firstNSpair ; # first NS opp
			# print "\t\tNS=$boarddata[2] EW=$boarddata[3] -- firstNSpairOpp[$bd_cntr]=$firstNSpairOpp[$bd_cntr]\n";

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
				# whereas TCG does so, but omits the direction!  (ACBLmerge) 1N <=> (TCG) A1 or 3E <=> A3EW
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
				$contract =~ tr/X/*/; $contract =~ s/\s//g; # BBOs double = X, not x; change to '*'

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
	# played, so skip bnums with no 'results'.)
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
    } else {delete $hd{$bnum} ;} # no need for this $hd{$bnum} which has no results
	}

	# $event{'hasOverallRanks'} = $hasOveralls ? $hasOveralls : 0 ;
	$event{'hasOverallRanks'} = $hasOveralls ;

	# optionally display %event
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

	# remove unneeded (now) keys from %hd: 'north', 'east', ... before we write
	# the JSON file, where they are not desired
	foreach my $bnum (sort numerically keys %hd ) {
		foreach my $dir ('north','east','south','west','parHTML') { # ok, maybe the last one isn't a direction
		  delete $hd{$bnum}{$dir}; 
		}
	}

  requirePackage('JSON::PP', 'Creating JSON data mining file');

	
  my $data = {'creator' => $bname, 'event' => \%event, 'pairs' => \%pairs, 'boards' => \%hd};
  if (! open(JOUT, '>', $dmfname)) {
    print STDERR "Unable to open/write: $dmfname\n"; exit($EXIT_FILE_ERR);
  }
	print "\n\tProducing JSON file $dmfname\n\n\n";
  print JOUT JSON::PP->new->encode($data);

	close(JOUT);  
	close(RESULTS);
  close(ACBLRESULTS);
  close(PBN) ;

	@boarddata = ();
	$pairsstr = ''; 
	$winnersPlayersBlock = '';
	%pairs = () ;
	%event = () ;

	reset ;
# shorten execution time?
	# next;

	##################################################################################
	#
	# before saying goodbye, update MySQL db from the JSON file.  Check for existing
	# results first.  If existing, delete all tables, then updateDBOle 
	#
	##################################################################################
	my $name 		 = $config->{db_name};
	my $host 		 = $config->{db_host};
	my $username = $config->{db_user};
	my $password = $config->{db_pass};

	use DBI;
	my $dbh =
	DBI->connect(
		"dbi:mysql:database=$name;host=$host:3306", 
		$username, $password, 
		{AutoCommit=>1, RaiseError=>1, PrintError=>0, mysql_ssl  => 1}
		) or die "Can't connect to db: $DBI::errstr";

	my $clubDB = "Corvallis New Deal";
	print "\n=== Updating MySQL DB for game $gameid club $clubDB\n";

	# detect existing entries in 'events' table - DANGER DANGER
	my $event_count = game_exists_in_mysql($dbh, $gameid, $clubDB);

	if ($event_count > 0)  { # entries already exist for this gameid!! Nuke 'em

		print "\n\tRemoving existing entries in all tables for $gameid \n";
		my $tblcntref = delete_all_tables($dbh, $gameid, $clubDB);

	}

	# where my Perl scripts live
	my $ps = "H:/Documents/bridge/BridgeDB/Perlscripts";

	print "\n\tUpdating all $clubDB $gameid tables \n";
	run_script("perl $ps/UpdateDBole.pl $dmfname");

	print "\n=== Finished Updating MySQL DB from $dmfname\n";

	##################################################################################
	#
	#  4) Update server with updated .HTM, .json, .xml files.
	#
	##################################################################################
	
		# local club dirs
	my $lCVdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Corvallis_results/$yyyy/$mm/";
	my $lNDdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/NewDeal_results/$yyyy/$mm/";
	my $lALdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Albany_results/$yyyy/$mm/";

	# server club dirs
	my $CVdir  = "/public_html/game_scores/Corvallis_results/$yyyy/$mm" ; 
	my $NDdir  = "/public_html/game_scores/NewDeal_results/$yyyy/$mm" ; 
	my $ALdir  = "/public_html/game_scores/Albany_results/$yyyy/$mm" ;

	# local dirs
	$lclubdir{Corvallis} = $lCVdir;
	$lclubdir{NewDeal} 	 = $lNDdir;
	$lclubdir{Albany} 	 = $lALdir;
	# remote dirs
	$rclubdir{Corvallis} = $CVdir;
	$rclubdir{NewDeal} 	 = $NDdir;
	$rclubdir{Albany} 	 = $ALdir;

	(my $clubname = $clubdir) =~ s/_results//;

	$ftp->cwd($rclubdir{$clubname}) or die "\t\tCouldn't change to server directory $rclubdir{$clubname}\n";
	$ftp->lcd($lclubdir{$clubname})  or die "\t\tCouldn't change to local directory $lclubdir{$clubname}$!\n";

	my $gmFiles = substr($gameid,0,6); # excise MAE & section
	my @localFileList = glob("$gmFiles*");
	push (@localFileList, $xmlfile) if defined $xmlfile;

	print "\n=== Copying new $gameid files to club website\n";
	foreach my $lf (@localFileList) {

		if (-s $lf) {
			print "\tftp Put-ing local file: $lf\n";
			$ftp->put($lf)  or warn "\t\t put $lf to server failed: $!\n" ;
		};
	}
	print "=== Finished copying\n";
	
} # next sortedhtmlfiles 

if ($ftp) { $ftp->quit; } 

##########################################################################################
#                                                                                        #  
#                                  Subroutines                                           #  
#                                                                                        #  
##########################################################################################

##########################################################################################
#
# next 3 subs stolen from PropagateXMLscores.pl
#

sub run_script {
    my ($cmd) = @_;

		my $startdate = scalar localtime;
		my $starttime = time();
		print "\n\t=== Running: $cmd at $startdate ===\n";

    system("$cmd");
    my $exit = $? >> 8;
		print "\t=== Exit code: $exit ===\n";

		my $enddate = scalar localtime;
		my $endtime = time();
		my $delta    = $endtime - $starttime ;
    print "\n\t=== Finished running: at $enddate after $delta sec ===\n";

		return $exit == 0;   # true on success, false on failure
}

sub game_exists_in_mysql {
  my ($dbh, $gameScn, $clubDB) = @_;

  my $sql = q{
	SELECT COUNT(*) FROM events WHERE GameId = ? AND club LIKE ?
  };

	my $clubsql 	= $clubDB . "%"; # so we can use "LIKE"
  my $sth = $dbh->prepare($sql);
	$sth->execute($gameScn, $clubsql);

  my ($count) = $sth->fetchrow_array;
	print "\tFound $count $gameScn event(s)\n";

  return $count ;
}

sub delete_all_tables {
  my ($dbh, $gameScn, $clubDB) = @_;

	my @tables = qw(events players results handsdd);
	my %tblcnt;

	for my $table (@tables) {

    my $sql = "DELETE FROM $table WHERE GameId = ? AND club LIKE ?";

		my $clubsql 	= $clubDB . "%"; # so we can use "club LIKE"
    my $sth = $dbh->prepare($sql);
    my $count = $sth->execute($gameScn, $clubsql)
			or warn "DELETE failed: " . $sth->errstr;

		print "\tDeleted $count rows FROM GameId $gameScn $table table\n";

    my $rows = $sth->rows;

		$tblcnt{$table} = $rows;
	}

  return \%tblcnt;
}

#
##########################################################################################
##########################################################################################
#
# next sub taken from ACBLAwardUpdater.pl
#
##########################################################################################
#
sub extract_pairs_for_section {
	my ($section) = @_;

	my $participants = $section->{PARTICIPANTS}[0];

	my @pairs;

	for my $pair (@{ $participants->{PAIR} }) {

		# Next block needed only for rare case when XML contains an
		# award whereas TXT has none for this pair
		my $ainfo = $pair->{CALCULATED_AWARD_INFO}[0];

		my $atype  		= $ainfo->{AWARD_TYPE}[0];          # "Section" or "Overall"
		my $astratnum = $ainfo->{AWARD_STRAT_NUMBER}[0];  # "3"
		my $astrat  	= $ainfo->{AWARD_STRAT_LABEL}[0];   # "C"
		my $place  		= $ainfo->{PLACE_IN_GROUP}[0];      # "1"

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
		 	stratnum  => $pair->{STRAT_NUMBER}[0],
		 	score     => $pair->{TOTAL_SCORE}[0],
			direction => substr($pair->{DIRECTION}[0] // '', 0, 1),
			awards  	=> \@awards,
			atype			=> $atype, 
			astratnum => $astratnum,
			astrat		=> $astrat,
			place			=> $place,
		};
	}

	return @pairs;
}
#
##########################################################################################


sub getcontent {
	($url, $ua) = @_ ;
	if ($opt_d) {print "\tGETting url = $url\n";}
	$req = HTTP::Request->new(GET => $url);
#	$req->referer("http://acbridge.org");
#	$req->referer("https://my.acbl.org/");
#	$req->header('Accept' => 'text/html');
#	$req->header('Accept-Language' => 'en-US,en;q=0.9');
	#
	#	Added 2/27/2026 w/help from AI
	#
	$req->header(
    'User-Agent'      => 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/121.0.0.0 Safari/537.36',
    'Accept'          => 'text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8',
    'Accept-Language' => 'en-US,en;q=0.9',
    'Referer'         => 'https://my.acbl.org/',
    'Connection'      => 'keep-alive',
    'Upgrade-Insecure-Requests' => '1',
    'Sec-Fetch-Dest'  => 'document',
    'Sec-Fetch-Mode'  => 'navigate',
    'Sec-Fetch-Site'  => 'same-origin',
    'Sec-Fetch-User'  => '?1',
);
	
	$ua->max_redirect(5);
	if (!$ua) {
		$ua = LWP::UserAgent->new();
	}
	$response = $ua->request($req);
	#	warn $response->as_string;
	if ($response->is_error()) {
		$| = 1; # to flush the next line
		# printf " %s\n", $response->status_line;
		return $response->status_line; 
	} else {
		$content = $response->content();
		# $bytes = length $content;
		# $count = ($content =~ tr/\n/\n/);
		# printf "%s (%d lines, %d bytes)\n", $response->title(), $count, $bytes;
		return $content ;
	}
}

sub findGame {
	($escdatestrToFind, $clubcontent) = @_ ;
	my @returnList = () ;
	@arrayOfLines = split "\n", $clubcontent ;
	return if ! $escdatestrToFind or ! $clubcontent ;
	while (@arrayOfLines) {
		$line = shift @arrayOfLines ;
		if ($line =~ /$escdatestrToFind/) {
			# ($untaggedline = $line) =~ s/<[^>]*>//gs ;
			# $untaggedline  =~ s/  //g ; # remove extra spaces
			# push @returnList, $untaggedline ; # date
			# print "$untaggedline\n"; # date

			$line = shift @arrayOfLines ; # event info
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline ;
			# print "$untaggedline\n"; 

			$line = shift @arrayOfLines ; # PAIRS

			$line = shift @arrayOfLines ; # rating - what we're after "Online NAP" e.g.
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline;
			# print "$untaggedline\n"; 

			$line = shift @arrayOfLines ; # "Mon Eve" , e.g.
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline;
			# print "$untaggedline\n"; 

			$line = shift @arrayOfLines ; # Tables
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline;
		}
	}
	return @returnList ;
}

sub parseFilename {
	my ($htmlf) = @_ ;

	$htmlf = abs_path($htmlf);
	my ($clubdir, $gameid, $date, $BBOGameNo, $MAE) ;

	# after 12/2022, I save the html files by CTRL-S from the browser; this method does NOT 
	# preserve the filename, 230102.BBO2023-01-02_VACB277004_67422_20A.E.html as they are 
	# stored in the TCG archive; instead, the browser saves the file according to the 
	# HTML tag <title>...</title>, which has a different format:
	# E.g.: 2023-01-02 #67419 Mid-Valley Open Mon 6 30.html  grump, grump

	if ($htmlf =~ /BBO/) { # from 5/2020 thru 12/2022
	  ($clubdir, $gameid, $date, $BBOGameNo, $MAE) = $htmlf =~
			/(\w+_results)\\\d+\\\d+\\(\d{6})\.BBO([\d-]+)_VACB\d{6}_(\d+)_.*?\.(\w)\.html/;
	#	if (! $clubdir) { # maybe no path provided, just filename?
	#	$clubdir = "NewDeal_results" ;
	#	($gameid, $date, $BBOGameNo, $MAE) = $htmlf =~
	#	/(\d{6})\.BBO([\d-]+)_VACB\d{6}_(\d+)_.*?\.(\w)\.html/;
	#	}
	} elsif ($htmlf =~ /Mid-Valley/ ) {
		# ($clubdir, $date, $BBOGameNo, $hour) = $htmlf =~  # forget about finding $hour!!
	  ($clubdir, $date, $BBOGameNo) = $htmlf =~ 
			/(\w+_results)\\\d+\\\d+\\([\d-]+) #(\d+).*?\.htm\w*/;
		 #/(\w+_results)\\\d+\\\d+\\([\d-]+) #(\d+) Mid-Valley.*?(\d+) \d+.*?\.htm\w*/; # second week of 1/23 was .html
		#$MAE = $hour == 1 ? 'A' : $hour == 6 ? 'E' : '?';
		$MAE = 'x';
		($gameid = $date) =~ s/[\s-]//g ; # remove space & '-'
		$gameid =~ s/^20//; #trim '20' from '2023'
	} else { # not a TCG game
		warn "Not a TCG game, but we'll try anyway.\n";
	  ($clubdir, $gameid, $MAE) = $htmlf =~ /(\w+_results)\\(\d{6})(\w)/;
	}
	# warn "Parsing $htmlf:\n clubdir $clubdir date $date BBOGameNum $BBOGameNo gameid $gameid$MAE\n";
	
	# debug
	# print "parseFilename returning $clubdir, $gameid, $date, $BBOGameNo, $MAE\n";
	return ($clubdir, $gameid, $date, $BBOGameNo, $MAE);
}

sub rankPairs {
	# within each strat, rank all pairs in that strat, comprehending ties
	my ($pPlaces, $pstratlist, $psortedpids, $ppairs) = @_ ;
	my @stratlist = @{$pstratlist} ;
	my %sortedpids = %{$psortedpids} ;
	my %pairs = %{$ppairs} ;
	my %Places = %{$pPlaces} ;

	my ($lowest_tie_place, $rankString, %allRank, $pid, @tiedpids, $flt ) ;
	my $tie_depth = 0 ;

	my   @pidlist ; # array of arrays
	if ($stratlist[2]) {
		push @{$pidlist[0]}, @{$sortedpids{'A'}}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # all pids
		push @{$pidlist[1]}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # strat B & C pids
		push @{$pidlist[2]}, @{$sortedpids{'C'}} ; # only C pids
	} elsif ($stratlist[1]) {
		push @{$pidlist[0]}, @{$sortedpids{'A'}}, @{$sortedpids{'B'}} ; # all pids
		push @{$pidlist[1]}, @{$sortedpids{'B'}} ; # strat B & C pids
	} else { 
		push @{$pidlist[0]}, @{$sortedpids{'A'}} ; # all pids
	}

	@{$pidlist[0]} = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } (@{$pidlist[0]} ); # sort descending
	@{$pidlist[1]} = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } (@{$pidlist[1]} ) if $pidlist[1] ;
	@{$pidlist[2]} = sort { $pairs{$b}{'Pct'} <=> $pairs{$a}{'Pct'} } (@{$pidlist[2]} ) if $pidlist[2] ;

  # Places is a hash of array: @Places{'A'}=[1,2,3,4,5] e.g.
	foreach $strat (@stratlist) {
		$lastPlace{$strat} = ${$Places{$strat}}[-1] ;
	} 
	# any rank/finish/place beyond $lastPlace{$strat} doesn't qualify for $award{$strat}

	for (my $indx=0; $indx<scalar @pidlist; $indx++) {
		my $strat = $stratlist[$indx] ; # $indx is effectively index of stratlist 
		# print "\nRanking strat $strat\n";
		for (my $place=1; $place<=scalar @{$pidlist[$indx]}; $place++) {
			my $oFi = $place - 1 ; # first place in @{$sortedpids[$indx]} is order-of-finish-index (oFi) 0 
			$pid = $pidlist[$indx][$oFi] ;
			# $flt = $pairs{$pid}{'Flt'} ;
			$flt = $pairs{$pid}{'Flt'} eq 'NE' ? 'A' : $pairs{$pid}{'Flt'} ; # change NE to 'A'

			# look for ties unless this place is beyond the last place in the depth{$strat} list
			if ($place > $lastPlace{$strat} ) { # beyond last lastPlace{$strat} rank?
				# print "$pid did not qualify for award in strat $strat\n";
				$allRank{$pid}{$strat} = '' ;
				next ;
			} else { # still assigning rank
				# save this 'place', then look ahead to next pids Pct.
				$lowest_tie_place = $place ; # current stratFinish up for grabs 
				# does the next pair ($oFi+1) have the same Pct? (tied?) 
				# but don't go beyond the last entry!
				# print "oFi=$oFi indx=$indx\n";
				while ($oFi+1<scalar @{$pidlist[$indx]} and ( $pairs{$pidlist[$indx][$oFi]}{'Pct'} == 
								 $pairs{$pidlist[$indx][$oFi+1]}{'Pct'} )) {

					my $nextPairspid = $pidlist[$indx][$oFi+1] ;
					my $nextPairsFlt = $pairs{$nextPairspid}{'Flt'} eq 'NE' ? 'A' : $pairs{$nextPairspid}{'Flt'} ; # change NE to 'A';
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
					$allRank{$prid}{$strat} = $rankString ;
				}
				# print " tied ",join ',',@tiedpids," rank=$rankString\n";
				$tie_depth = 0 ; # reset for next nth place tie search
				@tiedpids = () ; # reset the list of tied pids
			} else { # no ties
				# assign rankstring to this pair for strat f unless it is beyond $lastPlace{$strat}
				$rankString = "$place" ; # e.g. "3"
				# print "$pid rank=$rankString\n";
				$allRank{$pid}{$strat} = $rankString ;
			}
		} # end of loop for this pid for ($place)th place in strat $strat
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
#  "Sanctioned clubs may hold shortened regular open games with a minimum number of boards played of 12-17. 
#  Masterpoints are awarded at 60% of the award for open games."
#
# Online mp bonus: from 05/2020 thru 06/30/2021, online games masterpoint awards were 150% of club award.  Beginning 
# 7/1/2021 the bonus dropped to 125%. After 1/1/2022 there was no bonus - online games awarded 100% of F2F games.
#
# NAP games awarded 200% of club award, half-red, half-black.  
# STaC games ("silver linings week") awarded 150% of club award, all silver award.
# "Stardust week" games awarded 200% of club award, 75% black, 25% gold.
#
# Calculate available awards, for all pairs irrespective of depth of award, in order to deal with ties for last place
# which may require assigning award beyond the depth of award.
	my ($bd_cntr, $specialFactor, $pprcnt, $pstratlist, $pmplimits) = @_ ;
	my %prcnt = %{$pprcnt} ;
	my @stratlist = @{$pstratlist} ;
	my @mplimits = @{$pmplimits} ; 

	my (%Awards, %M ); # M is masterpoint limit restriction factor, strat dependent
	my $shortgame = 1; 

	$shortgame = 0.6 if $bd_cntr < 18 ; # if fewer than 18 bds played
	$specialFactor *= $shortgame ;

	# calculate M factor for each strat; build @stratlist
	for (my $indx=0; $indx < scalar @mplimits; $indx++) {
		my $strat = $stratlist[$indx] ;
	  if (   $mplimits[$indx] =~ /None/i ) { $M{$strat} = 1.0 ;}
		elsif ($mplimits[$indx] >=300 )      { $M{$strat} = 0.8 ;}
		elsif ($mplimits[$indx] >=200 )      { $M{$strat} = 0.7 ;}
		elsif ($mplimits[$indx] >= 50 )      { $M{$strat} = 0.6 ;}
		elsif ($mplimits[$indx] >= 20 )      { $M{$strat} = 0.5 ;}
		elsif ($mplimits[$indx] >= 10 )      { $M{$strat} = 0.4 ;}
		elsif ($mplimits[$indx] >=  5 )      { $M{$strat} = 0.3 ;}
	  else                                 { $M{$strat} = 0.2 ;}
	} 
	
	# DON'T stop calculating Award at the 'depth' of award; instead, cater to a tie for last place, when 
	# you must go to next place award (beyond the normal 'depth') in order to calculate a combined award
  my ($formula1Calc, $formula2Calc ) ;
	foreach my $strat (@stratlist) {
		if ($prcnt{$strat} > 15) {
			$Awards{$strat}{1} = sprintf("%4.2f", $specialFactor*$M{$strat}*1.50) ; # max award by rule
			$Awards{$strat}{2} = sprintf("%4.2f", $specialFactor*$M{$strat}*1.13) ; # 1.5 * 0.75 
			$Awards{$strat}{3} = sprintf("%4.2f", $specialFactor*$M{$strat}*0.85) ; # 1.5 * 0.75 * 0.75

			# compare
			# 4th place and beyond take the lower result from two formulas: 
			#   (1.5 * 4)/(p+5) where p=4 [0.67]    and    (0.35*prcnt*0.1) (pretend 1.5 limit does not apply)
			$formula1Calc = $specialFactor*$M{$strat}*0.67 ;
			$formula2Calc = $specialFactor*$M{$strat}*0.35*$prcnt{$strat}*0.1 ; # pretend 1.5 limit does not apply
			$Awards{$strat}{4} = sprintf("%4.2f", $formula1Calc < $formula2Calc ? $formula1Calc : $formula2Calc) ;

		  for (my $plc=5; $plc <= $prcnt{$strat}; $plc++ ) {
			  # compare
				# 5th place   "  (1.5 * 4)/(p+5) where p=5 [0.60] and (1/5)*prcnt*0.1 
				# 6th place   "  (1.5 * 4)/(p+5) where p=6 [0.55] and (1/6)*prcnt*0.1
				# 7th place   "  (1.5 * 4)/(p+5) where p=7 [0.50] and (1/7)*prcnt*0.1
				# ...
				$formula1Calc = $specialFactor*$M{$strat}*6/($plc+5) ;
				$formula2Calc = $specialFactor*$M{$strat}*(1/$plc)*$prcnt{$strat}*0.1 ; # pretend 1.5 limit does not apply
				$Awards{$strat}{$plc} = sprintf("%4.2f", $formula1Calc < $formula2Calc ? $formula1Calc : $formula2Calc) ;
			}
		} else { # fifteen or fewer pairs
			#debug
			# print "specialFactor=$specialFactor M{$strat}=$M{$strat} prcnt{$strat}=$prcnt{$strat}\n";
			$Awards{$strat}{1} = sprintf("%4.2f", $specialFactor*$M{$strat}*$prcnt{$strat}*0.1) ;
			$Awards{$strat}{2} = sprintf("%4.2f", $specialFactor*$M{$strat}*0.70*$prcnt{$strat}*0.1) ;
			$Awards{$strat}{3} = sprintf("%4.2f", $specialFactor*$M{$strat}*0.50*$prcnt{$strat}*0.1) ;
			$Awards{$strat}{4} = sprintf("%4.2f", $specialFactor*$M{$strat}*0.35*$prcnt{$strat}*0.1) ;
		  for (my $plc=5; $plc <= $prcnt{$strat}; $plc++ ) {
			  $Awards{$strat}{$plc} = sprintf("%4.2f", $specialFactor*$M{$strat}*0.1*(1/$plc)*$prcnt{$strat} );
			}
		}
	}
	if ( $specialFactor==99 ) { # if special game, rewrite strat A awards using the General Formula
		my ($B, $R, $P, $T) ;
		$B = ((0.5*$prcnt{'A'})+10)/60 ;
		$R = 7 ; # 'Club Special Game' rating - almost always 7, except NAP is 9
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
# Awards automatically cut off at depth of award but watch for ties.
#
#	Assign to %Pts each earned award to the $pid who placed in nth place in each strat
#   Inputs:
#   	@sortedAllRanked = [B2, B6, B12, B8, B13, B5, B11, B15, ... ] ; e.g. pids 
#   																									sorted by Pct (non-award winners in it)
#			$$allRanked{'B6'}{'A'} = 2 ; (second place)
#			$$Awards{'A'}{2}    = 1.36 ;
#			@$Places{'A'} = [1,2,3,4,5,6] ; first six places win award
#			
#		Temporary store of awards for each pid and strat
#			$Pts{$pid}{$strat}  = x.xx ;
#
# Suppose flt C pair B13 finished  5th in A, tied 3rd/4th in B,  tied 1st/2nd in C
#					      $allRanked{B13}{'A'}=5        {'B'}=3/4           {'C'}=1/2
# Suppose cal'd $Awards{'A'}{5} =     0.38
#                      {'B'}{3}+{4}/2 =          0.49
#                      {'C'}{1}+{2}/2 =                            0.54
#  Assign $Pts:
#			           $Pts{B13}{'A'} =     0.38
#			           $Pts{B13}{'B'} =                0.49
#			           $Pts{B13}{'C'} =                                   0.54
# How:
# Traverse pid list sorted by Pct.  Identify their finish in each strat from allRanked.  
# 	Assign the award due to that finish in $Pts{$pid}{$strat}.
# 	Comprehend ties by combining shared awards.  
# 	Disallow 'NE' pairs from award, but assign Rank if within depth of award.
#
#  Final step: 
#    assign largest $Pts{$pid} to $Awd{$pid}; 
#    assign associated strat 	 to $Rsn{$pid}; 
#    assign associated rank 	 to $Rank{$pid}
#
#    $Awd{B13} = 0.54 ;
#    $Rsn{B13} = 'C'  ;
#    $Rank{B13} = 1   ;
#

	my ($pallRanked, $psortedAllRanked, $ppairs, $pstratlist, $pPlaces, $pmyAwards) = @_ ;
	my %allRanked = %{$pallRanked} ; 
	my @sortedAllRanked = @{$psortedAllRanked} ;
	my %pairs = %{$ppairs} ;
	my @stratlist = @{$pstratlist} ;
	my %Places = %{$pPlaces} ;
	my %myAwards = %{$pmyAwards} ;

	my (%Pts, %Rank, $pRank, %Awd, $pAwd, %Rsn, $pRsn ) ;
	# $Pts{pid}{strat} is temporary store of all possible point awards for 
	# all strats for this pid. Sorting %allranked is impossible due to potential ties, 
	# so traverse @sortedpids which includes all pids, whether ranked or not.  
	# If not ranked, move on. 

	my ($lowest_tie_place, $highest_tie_place, $finish, $pid, @tiedpids, $flt, $tie_depth ) ;
  my $combinedAward = 0 ; 

	# Loop thru the pidlist, and assign each award to %Pts{$pid}{$strat} for each rank 
	# in each eligible strat for each pid who finished in that strat in that place.  
	# Watch for NE pairs.

	my $NEFinish = '' ; # save the finish of a NE pair: $NEFinish = $finish; 
											# pairs who finish behind this pair receive the previous pid's award

	# if ($opt_d) { print "\n\tpair flt Rnk1 PtsA Rnk2 PtsB Rnk3 PtsC\n" };
	foreach my $pid (@sortedAllRanked ) {
		$flt = $pairs{$pid}{'Flt'} ;
		if ($flt eq 'NE' ) { # if not eligible for award
			# print "\t$pid is ineligible for award\n" ;
			$finish = $allRanked{$pid}{'A'} ; # 'NE' pairs always in strat 'A'
			$NEFinish = $finish ; # save this finish; award for this pid (if any) goes to the next ranked pid
			next ; # get next pid, or done
		}
		# if ($opt_d) { print "\t$pid    $flt"};
		foreach my $strat (@stratlist) {
			next if ($flt lt $strat) ;
			$finish = $allRanked{$pid}{$strat} ; # finish is "Rank" within strat $strat
			next if ! $finish ;                  # go to next strat if not ranked in this strat; 

			# If you got here, this pair earned award, or at least was ranked in this strat.  
			# For strat A finish only, if an NE pair finished above them, 
			# then the NE pair's award goes to this pair, and each following strat A finisher 
			# also gets the next higher award.  So if $NEFinish exists, assign the award for 
			# the next-higher finish ($finish-1) to this pair.  
			# But first check for ties.  If the NE pair tied, edit results by hand.  
			# It's too messy to deal with.
			# Check for ties across strats; lower strat pair doesn't combine with higher strat, 
			# but instead shares with lower strat pair, if any.  Sheesh.
			if ($finish =~ /(\d+)\/(\d+)/ ) {
				$lowest_tied_finish = $1;
				$highest_tied_finish = $2;
				$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
				for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
					$combinedAward += $myAwards{$strat}{$lowest_tied_finish+$indx} ;
				}
				$Pts{$pid}{$strat} = sprintf("%4.2f", $combinedAward / ($tie_depth + 1 ) ) ;
				$combinedAward = 0 ; # reinitialize
			} else { # not a tied finish
				my $newfinish = $finish;
				if ($strat eq 'A' and $NEFinish ) {
					$newfinish = $finish - 1 ;
				}
				$Pts{$pid}{$strat} = $myAwards{$strat}{$newfinish} ;
			}
			# if ($opt_d) { 
			# 	print "   $finish $Pts{$pid}{$strat}" ;
			# }
			# if ($opt_d) { 
			#  print " is eligible for $Pts{$pid}{$strat} pts\n" ;
			# }
			# end the loop when you've exhausted all the Places for this strat to %Pts{$pid}{$strat}
			# last if ((scalar @{$Places{'A'}} == 0 ) 
			# 		 and (scalar @{$Places{'B'}} == 0 ) 
			# 		 and (scalar @{$Places{'C'}} == 0 ));
		} # end of loop of strats
		# print "\n";
	} # end loop of sorted pairs

	# Compare all possible flighted awards and assign the biggest one.

	# Loop thru all pids and all strats again to find the largest award if multiple 
	# %Pts{$pid}{$strat} entries found for $pid in $strat
	#   e.g. could find 5th(A), 3rd(B), 1st(C) for a C pair.  Assign largest award.
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid}{'Flt'} ; # exclude 'NE' pairs since they have no award
		next if $flt eq 'NE' ;
		foreach my $strat (@stratlist) {
			next if ($flt lt $strat ) ; # prevent poaching of lower award by higher strat pids 
																	# - unnecessary since rankPairs ensures this
			next if not defined $Pts{$pid}{$strat} ;
			if (scalar keys %{$Pts{$pid}} > 1 ) { # sort mulitple strat Pts awards for 'B' & 'C' pairs
				my @fltlist = sort { $Pts{$pid}{$b} <=> $Pts{$pid}{$a} } (keys %{$Pts{$pid}} ); # sort descending
				$Awd{$pid}  = $Pts{$pid}{$fltlist[0]};
				$Rsn{$pid}  = $fltlist[0] ;
			} elsif ( $Pts{$pid}{$strat} ) { # must be 'A' pair
				$Awd{$pid} = $Pts{$pid}{$strat} ;
				$Rsn{$pid} = $strat ;
			} else { # 'gap' pid with no award, but still ranked higher than other ranked pairs
				$Awd{$pid} = '' ;
				$Rsn{$pid} = '' ;
			}	
		}
	}

	my $winner = 0;
	# Loop through all pids.  Look for ties.  Deplete $Places{$strat} for all strats 
	# for which this pid is eligible. 
	# If no Places{$strat} are available for this pid, 
	# then delete %Awd{$pid} & %Rsn{$pid} & %finish{$pid}{$strat}
	# If tied for last available Place, the award is the sum of last place added to 
	# next necessary Place(s).
	# if ($opt_d) { print "\n\n" };
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid}{'Flt'} ; # exclude 'NE' pairs since they have no award
		foreach my $strat (@stratlist) {
			# my $finish = defined $allRanked{$pid}{$strat} ? $allRanked{$pid}{$strat} : '-' ;
			# my $awd = defined $Pts{$pid}{$strat} ? $Pts{$pid}{$strat} : '' ;
			next if $flt lt $strat or $flt eq 'NE'; # s/b redundant
			next if scalar @{$Places{$strat}} == 0 ; # if all award places have been handed out
			next if ! $allRanked{$pid}{$strat} ;
			# if ($opt_d) { 
			# 	print "Examining $pid $flt finish=$allRanked{$pid}{$strat}\($strat\) Awd=$Pts{$pid}{$strat} \n" ;
			# }
			if ( @{$Places{$strat}} and ($flt ge $strat ) ) { # Any Places left in depth of strat 
																												# $strat for this pid without poaching?
				$winner++;
				# check for ties before depleting Places.  
				# If tied, 
				#  1) deplete Places for each tied pid.  
				#  2) shift @sortedAllRanked list for each tied pid except the original pid
				$finish = $allRanked{$pid}{$strat} ; # finish is "Rank" within strat $strat
				if ($finish =~ /(\d+)\/(\d+)/ ) { # is tied
					$lowest_tied_finish = $1;
					$highest_tied_finish = $2;
					$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
					for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
						shift @{$Places{$strat}} ; # deplete Places{$strat} for each tied pid
						shift @sortedAllRanked if $indx < $tie_depth ; # advance pidlist 1 less than Places
					}
				} else { # is not tied
					shift @{$Places{$strat}} ; # deplete Places{$strat}
				}
			}
		}  # next $strat
		if (! $winner ) {
			# if ($opt_d) { print "Removing award from $pid\n\n" };
			delete $Awd{$pid} ; # beyond the depth of award for all flts
			delete $Rsn{$pid} ;
		} else { # you get to keep your award
			my $awd = defined $Awd{$pid} ? $Awd{$pid} : '-' ;
			my $rsn = defined $Rsn{$pid} ? $Rsn{$pid} : '-' ;
			# if ($opt_d) { 
			# print "Best award $awd\($rsn\) for $pid\n\n" ;
			# }
			$winner = 0; # reset 
		}
		# last test:
		# all Places{$strat} empty ?  Then yer done. 
		# The remaining pids are, um, not winners.  
		# They are beyond the depth of despair, er, award.
	}
	# if ((scalar @{$Places{'A'}} == 0 ) 
	# and (scalar @{$Places{'B'}} == 0 ) 
	# and (scalar @{$Places{'C'}} == 0 )) {
	# if ($opt_d) { print "No further winners \n" };
	# }

  $pRank = \%Rank; $pAwd = \%Awd; $pRsn = \%Rsn ;

	return ($pRank, $pAwd, $pRsn) ;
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

sub finishToOrdinal {
  my ($finish) = @_ ;
	my $ordinal = "nth";

	my ($lfinish, $hfinish, $origFinish ) ;

	# handle '/' when tied
	if ( $finish =~ m/\// ) {
		($lfinish, $hfinish) = split '/', $finish ;
		$origFinish = $finish ;
		$finish = $hfinish ;
	}

	# treat $finish as a string
	my $digit      = substr("$finish",-1,1) ; # ones
	my $tens       = substr("$finish",-2,1) ; # tens
	my $notdigits  = substr("$finish",0,-1) ; # tens and above

	if    ($digit eq '1' and ($notdigits eq '' or $tens eq '0' or $tens ge '2') )   {$ordinal= "$notdigits" . '1st';}
	elsif ($digit eq '2' and ($notdigits eq '' or $tens eq '0' or $tens ge '2') )   {$ordinal= "$notdigits" . '2nd';}
	elsif ($digit eq '3' and ($notdigits eq '' or $tens eq '0' or $tens ge '2') )   {$ordinal= "$notdigits" . '3rd';}
	# elsif ($finish =~ /N/i)                                                         {$ordinal= 'NE' ;}
	else {$ordinal = "$finish" . 'th';}

	if ($origFinish) {
		$ordinal = $lfinish . '/' . $ordinal ;
	}
	return $ordinal ;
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
	# in the opening leaders hand.  leadsolver expects hand data like that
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
  # Returns the users application directory for ACBLmerge.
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


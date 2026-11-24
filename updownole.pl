#!/usr/bin/perl -w
#
#   New version updownole.pl to accommodate new field "old" in the 'results'
#   table.
#
# 	Cron job called to download game results to my laptop's mirror drive
# 	of game results, plus upload those results to the game db hosted by
# 	Siteground, via a call to perlscripts/updateDB.pl with the json file
# 	for that game as an argument.
#
# 	There is no urgency to update the DB, but posting of any club's BBO
# 	games should be accomplished promptly, since I edit the BBO HTM
# 	results file, produce a PBN HR file from it, then produce a PDF HR
# 	file from the PBN file.  The default for players in that game is The
# 	Common Game results which is adequate, but which has many issues.
# 	In any case, producing/acquiring the .json file for each game is
# 	necessary to update the DB.
#
#
# 	Method: For club games processed by DAP: If a game is found from today on
# 	the club website, under that club's folder hierarchy, download all of the
# 	files to my mirror folder, then run "updateDB.pl <jsonfile>"
#
# 	For BBO/TCG games: From the DOW and date determine the expected
# 	gameid.  Sun, Tues, Wed, Fri, Sat, Sun can be executed late in the
# 	day.  However, on Mon and Thu, ND/Mid-Valley and CV 99er club games
# 	may be hosted by BBO & TCG: As soon as possible after the Mon & Thu
# 	games, download the TCG results from
# 	http://tcgcloud.bridgefinesse.com/ClubWebHost/$clubNum/ & get the
# 	PBN & PDF HR files as well, since TCG runs much faster if it doesn't
# 	have to assemble the hands on-the-fly.  Perform TCG2.pl to create a
# 	modified HTM results file plus the .json file required by
# 	UpdateDB.pl, lak dis: TCG2.pl -d -p "...#89340 Mid-Valley Open NAP
# 	Thur 1 00.htm" 
#
# 	Next, upload the original HTM results file (for reference only) as
# 	well as the normalized results file $GameID.HTM, plus $GameID.pbn
# 	and $GameID.pdf files to the club website.  (Since TCG sometimes
# 	delays downloading the .pbn and .pdf files to Mid-Valley's
# 	website, avoid the delay by creating a .pbn for these BBO games
# 	from the results (the -p option)).  
#
# 	If it's necessary to create our own PDF from the pbn, execute a javascript
# 	BridgeComposer file similar to below createPDF.js var bc =
# 	WScript.CreateObject('BridgeComposer.Object'); bc.CurrentDirectory = ??
# 	bc.Open('boards.pbn'); ? bc.DoubleDummyAllBoards(); unnecessary
# 	bc.SaveAsPdf('boards.pdf'); WScript.Echo('Done!');
#
# 	Final check: Detect changes in any files created in the previous 30
# 	days (from score corrections and the like), and download the new
# 	versions of the files.  If they're already in the db, they need to be
# 	deleted from the db, and the new results uploaded to the db.  Do that
# 	manually, since deleting from the DB gives me the heebie-jeebies in
# 	the best circumstances.
#
# 	Any operation that involves deleting from the SQL db is fraught, so
# 	at first, display a notification, then, once accurate detection is
# 	proved, incorporate this feature after reliability is demonstrated.
#
# 	11/22/2026  Added ftp credentials' retrieval from config.pl instead of
# 	embedding them.  This allows this script to be safely added to my PS repo.
# 	Modified DBI->connect to add ', mysql_ssl  => 1' to the option hash.
# 
# 	9/15/2026 Using new Strawberry Perl
# 	- Added new version of ftp, MyFTP which adds forgotten lcd functionality.
# 	- Added accompanying ftp->lcd(localdir) to each ftp->cwd(remotedir) 
# 	- Modified sub calcdeltatime() to modify the string $minutes:: which looks
# 		like a package var.
#
# 	6/10/2026 
# 	- Add ole to DB, which means updating the DB with updateDBole.pl
#
# 	9/5/2025  
# 	- Modified to prepend "perl " to each cmd string, by modifying $ps path var
#
# 	9/18/2025  
# 	- Added check for /BBO/ in sub findGamelinks to sift out TCG bogus 
# 		results like 
# 		tcgcloud.bridgefinesse.com/ClubWebHost/277004/250918.L4CA.A.html 
# 		instead of 
# 		tcgcloud.bridgefinesse.com/ClubWebHost/277004/250918.BBO2025-09-18_VACB277004_41042_15A.A.html
#
# 	WAS: my $ps = "\\Documents\\bridge\\BridgeDB\\Perlscripts\\" ;
# 	IS:  my $ps = "H:\\Perl\\bin\\perl \\Documents\\bridge\\BridgeDB\\Perlscripts\\" ; # req'd for Win11
#
# 	$TCGcmd = "$ps" . "TCG2.pl" ;
# 	$updatecmd = "$ps" . "UpdateDB.pl" ; !! OBSOLETE
# 	$updatecmd = "$ps" . "UpdateDBole.pl" ;
#
# 	Required by Win11 which refuses to add parameters when a perl script is
# 	submitted on the cmd line, or via ` ... ` syntax.  Grrr.

# 	allow fruitless opening and reading from a URL
use LWP::UserAgent; 
use HTTP::Request; 
use HTTP::Response; 
use URI::Heuristic;

# allow connecting to club mySQL DB
use DBI; my $dbh ;

# allow handy date manipulation
use Date::Calc qw(Add_Delta_DHMS) ;

my (@date, $yyyy, $yy, $mm, $Month, $dd, $dow, $DOW, $localmtime,
	$servermtime, $delta, $ftp, $serverDir, $localDir, $yearLastGame,
	$monLastGame, $dayLastGame, $SecsToLookBack, $now, @LookBackDate,
	$LookBackDateInSecs);

$now  = localtime() ; # in seconds

@date = localtime(); # mixed array 

$yyyy = $date[5] + 1900 ; 
$yy   = sprintf("%02d", $date[5] % 100); 
$mm = sprintf("%02d", $date[4] + 1) ; 
$dow  = $date[6] ; # zero based 
$dd = $date[3] ;

# debug - look back for missing results from n days ago
if (@ARGV) { # days to 'look back' 
	if ($ARGV[0] =~ /\d+/ ) {
		# convert lookback period from days to seconds 
		$SecsToLookBack = abs($ARGV[0]) * 24 * 60 * 60 ; 
		$lookbackDateInSecs = time() - $SecsToLookBack ; 
		@LookBackDate = localtime($lookbackDateInSecs );
		
		# overwrite the previous values
		$yyyy = $LookBackDate[5] + 1900 ; 
		$yy   = sprintf("%02d", $LookBackDate[5] % 100); 
		$mm   = sprintf("%02d", $LookBackDate[4] + 1) ; 
		$dow  = $LookBackDate[6] ; # zero based 
		$dd   = $LookBackDate[3] ;

	} 
} else { $ARGV[0] = 0; }

$dd   = sprintf("%02d", $dd) ;

$DOW  = (Sun, Mon, Tue, Wed, Thu, Fri, Sat)[$dow] ; 
$Month= (Jan, Feb, Mar, Apr, May, Jun, Jul, Aug, Sep, Oct, Nov, Dec)[$date[4]] ;

print "looking back $ARGV[0] day(s) - to $DOW $yy\/$mm\/$dd\n";


# operate as an ftp client
use MyFTP; # provides 'lcd' command, but 'new' has new syntax

# server club dirs
my $CVdir  = "/public_html/game_scores/Corvallis_results/$yyyy/$mm" ; 
my $NDdir  = "/public_html/game_scores/NewDeal_results/$yyyy/$mm" ; 
my $ALdir  = "/public_html/game_scores/Albany_results/$yyyy/$mm" ;

# local club dirs
my $lCVdir = 
	"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Corvallis_results/$yyyy/$mm/" ;

my $lNDdir = 
	"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/NewDeal_results/$yyyy/$mm/" ;

my $lALdir = 
	"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Albany_results/$yyyy/$mm/" ;

my @remDir   = ($CVdir, $NDdir, $ALdir) ;
my @localDir = ($lCVdir, $lNDdir, $lALdir) ;


# Perscripts location
# my $ps = "\\Documents\\bridge\\BridgeDB\\Perlscripts\\" ; Nope
my $ps = "perl /Documents/bridge/BridgeDB/Perlscripts/" ; # req'd for Win11
my $TCGcmd = "$ps" . "TCG4.pl" ;
my $updatecmd = "$ps" . "UpdateDBole.pl" ;


my @clubname = ('Corv', 'NewDeal', 'Alb') ;

# 	SQL syntax
my @DBclubname=('Corvallis Dup%', 'Corvallis New%', 'Albany Dup%') ; 

my @clubnum  = ('138248', '277004', '196253') ;
my @dirHandle= ('CV', 'ND', 'AL') ;

my ($TXTfn, $BWSfn, $PBNfn, $PDFfn, $JSONfn, $HTMfn, $PBNPLUSfn, $htmfn) ;
my $gmid   = $yy . $mm . $dd ;



##################################################################
# 
# start search here
# 
##################################################################

print "\n++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++\n";
print "+                                                                    +\n";
print "+ Searching for game results from ${DOW}'s games: file like ${gmid}*     +\n";
print "+                                                                    +\n";
print "++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++++\n\n\n";



##################################################################
# 
# connect and login to ftp server acbridge.org (hosted by siteground.com)
#
##################################################################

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

$ftp = MyFTP->new({Host  => "$ftphost",
											Debug => 0,}) or die "Can't connect: $@\n";
$ftp->login($ftpuname, $ftppwd) or die "Couldn't login\n";
$ftp->binary(); # necessary for ACx, BWS files,

my (@localFileList, @serverFileList ) ;
my ($MAE, $MAEsection, $section) ;
my (@TCGoutput, @Updateoutput);

##################################################################
#
# look for today's game results in each club's server dir 
#
##################################################################

CLUB:
for my $i (0..2) { # 'Corv', 'NewDeal', 'Alb'

	# skip BBO game search for Albany; remove this line if Albany ever offers
	# a TCG/BBO game
	if ($i != 2) { 

		# BBO/TCG results are handled different from DAP/f2f games  

		# Corvallis and New Deal club can have results from BBO.  Special search
		# required.  Look for newest BBO/TCG results from
		# http://tcgcloud.bridgefinesse.com/ClubWebHost/$clubnum[$i]/ 
		# If results found for this session, copy html, PBN & PDF from TCG website
		# to my local disk; then run TCG2.pl on the html results file 
		# If find converted .HTM output file on local disk, no need to run TCG2!!

		print 'v-' x 30, "v\n";
		print "\n\n Looking for $clubname[$i] TCG/BBO games \n";
		$ftp->cwd($remDir[$i]) or die 
			"\t\tCouldn't change to server directory $remDir[$i]\n";

		# save list of $gmid files on server club dir; 
		# N.B. could be >1 on Mon eve, when open + 199er games may play at about
		# the same time dir return might look like: (most recent first)
			# 250217.BBO2025-02-17_VACB277004_59345_20A.E.html - 199er section B
      # 250217.BBO2025-02-17_VACB277004_59349_20A.E.html - open section A 
      # 250217E.pbn 
      # 250217E.pdf
      # 250217EA.HTM 
      # 250217EA.json 
      # 250217EB.HTM
			
		# warn "\t\tCan't get list of $gmid files from $remDir[$i]: $!\n";
		@serverFileList = grep { /$gmid/ } $ftp->dir("-1") ; 

		# search server then search TCG site; if none on either site, move to next
		# club
		if ( ! scalar @serverFileList ) {
			print "\tFound no $clubname[$i] $gmid files on club website\n";
			print "\tLooking next on $clubname[$i] TCG website\n";
			# look for online game results from today on TCG website
			#
			# https://tcgcloud.bridgefinesse.com/ClubWebHost/277004/250220.BBO2025-02-20_VACB277004_5307_14A.A.html
			# https://tcgcloud.bridgefinesse.com/ClubWebHost/277004/250217.BBO2025-02-17_VACB277004_59349_20A.E.html
			# https://tcgcloud.bridgefinesse.com/ClubWebHost/277004/250217.BBO2025-02-17_VACB277004_59345_20A.E.html
			# 

			my $ua = LWP::UserAgent->new();
			# $ua->agent("Mozilla-Firefox/118.0.1");
			$ua->agent("Mozilla/5.0 (Windows NT 10.0; Win64; x64)");
			my $TCGcluburl   = "http://tcgcloud.bridgefinesse.com/ClubWebHost/$clubnum[$i]/" ;
			# list of TCG BBO game results from last 30 days
			my $TCGrecentGamesList = getcontent ($TCGcluburl,$ua) ; 

			# check for CloudFare denial of access: "403 Forbidden" response
			next if (! defined $TCGrecentGamesList) ;

			# my $TCGgamelink = findGameLink ($gmid, $TCGgamelist) ;
			my @TCGTodaysGameList = findGameLinks ($gmid, $TCGrecentGamesList ) ;
			print "\t\tFound no $gmid files on $clubname[$i] TCG website\n" 
				if !@TCGTodaysGameList ;

			while (@TCGTodaysGameList) {
				my $TCGgame = shift @TCGTodaysGameList ;
				print "\t\tFound unprocessed TCG $clubname[$i] link: $TCGgame\n";
				chdir $localDir[$i]      or die 
					"\t\tCouldn't change to local directory $localDir[$i]: $!\n";
				$ftp->lcd($localDir[$i]) or die 
					"\t\tCouldn't change to server directory $localDir[$i]\n";
				$ftp->cwd($remDir[$i])   or die 
					"\t\tCouldn't change to server directory $remDir[$i]\n";

				my $TCGgameContent = getcontent ($TCGgame, $ua) ;
				#($TCGgameFile = $TCGgamelink) =~ s/.+?$clubnum[$i]\///i ; # strip URL path
				($TCGgameFile = $TCGgame) =~ s/.+?$clubnum[$i]\///i ; # strip URL path
				my $TCGfullfn = "$localDir[$i]" . $TCGgameFile ;
				open (TCGGAME, ">$TCGfullfn") or die "$TCGfullfn: $!\n" ;
				print TCGGAME $TCGgameContent ;
				print "\t\tSaved to $TCGfullfn\n" ;
				close TCGGAME; 
		 
				($MAE) = $TCGfullfn =~ /VACB.*?\.(\w)\.html/; # VACB-yadda-.E.html

				# Get .pbn & .pdf hand record files 
				# (Since TCG is usually slow putting the HR on their website, produce
				# our own versions if not found.)
				# 
				# TCG lingo
				my $TCGTZ = $MAE eq 'A' ? 'Redz' : $MAE eq 'E' ? "Nite" : '?';
				#
				# Before running TCG2.pl download the pbn file, if available - avoids
				# DDA chore.
				#
				# Get PBN
				# 
				my $TCGPBN = $gmid . $TCGTZ . "HandRecord.pbn" ;
				my $PBNurl = "https://tcgcloud.bridgefinesse.com/$TCGTZ"."PBN/$TCGPBN" ;
				my $PBN    = getcontent($PBNurl, $ua) ; # pbn file
				# if got pbn, save it in a fn WE like, not TCG; upload to website later
				$PBNfn = $gmid . $MAE . ".pbn";
				if ($PBN) {
					print "\tSuccessfully downloaded TCG PBN HR file $TCGPBN as $PBNfn\n";
					open (TCGPBN, ">$PBNfn") or die "$PBNfn: $!\n" ;
					print TCGPBN $PBN ;
					close TCGPBN;

					print "\t\tUploading local PBN file $PBNfn via ftp\n";
					$ftp->binary(); # necessary for PDF, ACx, BWS files
					$ftp->put($PBNfn) or warn "\t\tCan't send $PBNfn to server: $!\n" ;
				} else {
					print "\t$PBNfn not found on TCG site yet.  Will create PBN during run of TCG2.pl\n";
				}

				#
				# Get PDF 
				#
				my $TCGPDF = $gmid . $TCGTZ . "HandRecord.pdf" ;
				my $PDFurl = "https://tcgcloud.bridgefinesse.com/$TCGTZ"."PDF/$TCGPDF" ;
				my $PDF    = getcontent($PDFurl, $ua) ;
				$PDFfn = $gmid . $MAE . ".pdf";
				# if got pdf, save it, then upload it later
				if ($PDF) {
					print "\tSuccessfully downloaded TCG PDF HR file $TCGPDF as $PDFfn\n";
					open (TCGPDF, ">$PDFfn") or die "$PDFfn: $!\n" ;
					binmode TCGPDF ;
					print TCGPDF $PDF;
					close TCGPDF;

					print "\t\tUploading local PDF file $PDFfn via ftp\n";
					$ftp->binary(); # necessary for PDF, ACx, BWS files
					$ftp->put($PDFfn) or warn "\t\tCan't send $PDFfn to server: $!\n" ;
				} else {
					print "\t$PDFfn not found on TCG site yet.  Will create PDF via BridgeComposer from PBN created by TCG2.pl\n";
				}

				print "\tRunning TCG2.pl -d -p $TCGfullfn\n" ;
				@TCGoutput = `$TCGcmd -d -p $TCGfullfn` ;
				print '- ' x 30, "\n";
				print @TCGoutput ;
				print '- ' x 30, "\n";
				while (@TCGoutput) {
					$line = shift @TCGoutput ;
					if ($line =~ /Producing output file/ ) {
						chomp $line;
						$HTMfn = substr($line,-12) ; # like 230821EA.HTM
						print "Produced $HTMfn\n";
					}
				}

				# if successful, ftp to server TCGdir
				my @parts 	= split(/\./,$HTMfn) ;
				$MAE        = substr($parts[0],6,1) ; # E  from 230821EA.HTM 
				$MAEsection = substr($parts[0],6,2) ; # EA from 230821EA.HTM 

				# Before ftp'ing to the server dir, check if already there
				print "\tcopying original and modified results files, JSON and HR files to server.\n" ;
				#
				# upload the original (defective) source .html
				#
				print "\t\tUploading original TCG results file $TCGgameFile via ftp\n";
				$ftp->put($TCGgameFile) or warn 
					"\t\tCan't send $TCGgameFile to server: $!\n" ;

				print "\t\tUploading modified results file $HTMfn via ftp\n";
				$ftp->put($HTMfn)       or warn 
					"\t\tCan't send $HTMfn to server: $!\n" ;

				$JSONfn = $gmid . $MAEsection . ".json";
				print "\t\tUploading JSON file $JSONfn via ftp\n";
				$ftp->put($JSONfn)      or warn 
					"\t\tCan't send $JSONfn to server: $!\n" ;

				#
				# upload the PBN file if TCG version was not available
				#
				# if we didn't find the TCG PBN HR, upload the version that TCG2.pl
				# produced
				if (!$PBN) { 
					print "\t\tUploading PBN HR file $PBNfn via ftp\n";
					$ftp->put($PBNfn) or warn 
						"\t\tCan't send $PBNfn to server: $!\n" ;
				}
				#
				# upload the PDF file if TCG version was not available
				#
				if (!$PDF) { # if we didn't find the TCG PDF HR, use Bridgecomposer to create it
					my $BC = 'C:/Program Files/Bridge Club Software/BridgeComposer/BridgeComposer.exe ' ;
					print "\tUsing BridgeComposer to create PDF hand record $PDFfn\n" ;
					my @createPDFoutput = `"$BC" $PBNfn \/pdf $PDFfn`;
					print @createPDFoutput ;
					if (-s $PDFfn) {
						print "\tSuccessfully created PDF HR file $PDFfn\n";
						$ftp->binary(); # necessary for PDF, ACx, BWS files
						print "\t\tUploading pdf HR file $PBNfn via ftp\n";
						$ftp->put($PDFfn) or warn 
							"\t\tCan't send $PDFfn to server: $!\n" ;
					} else {
						print "\tFailed to create PDF HR file $PDFfn\n";
					}
				}
			}
		} else { # >= 1 file on server matched $gmid 
			print "\tFound $clubname[$i] results for $gmid on server.  No need to get again, right?\n";
		}

		# run $updatemcd on the json file if my DB has no results from this game
		if ($JSONfn) {
			$dbh = DBconnect() ;
			my $MySql = "SELECT GameId FROM events where GameId = \"$gmid$MAEsection\" and club like \"$DBclubname[$i]\"" ;
			print "\n\tquery=$MySql\n" ;
			my @row_ary = $dbh->selectrow_array($MySql);
			if (@row_ary) {
				foreach my $row (@row_ary) {
					print "\t\t$row\n" ;
					print "\t\tno need to Run $updatecmd on $JSONfn\n" ; 
				}
			} else {
				print "Found empty row from $MySql\n";;
				@Updateoutput = `$updatecmd $JSONfn` ;
				print @Updateoutput ;
			}
		}

		print '^-' x 30, "^\n\n";
	}

	####################################################################
	#
	# Find DAP-produced files from this club, if any
	#
	####################################################################
		
	print 'v-' x 30, "v\n";
	print "\n Looking for $clubname[$i] DAP-produced club games \n";
	$ftp->cwd($remDir[$i]) or die 
		"\t\tCouldn't change to server directory $remDir[$i]\n";
	# save list of $gmid files in server list
	@serverFileList = grep { /$gmid/ } $ftp->dir("-1") ; # or warn "\t\tCan't get list of $gmid files from $remDir[$i]: $!\n";

	# show what you found, or move to next club if nothing to show
	if (! scalar @serverFileList ) { # >= 1 file matched $gmid
		print "\tFound no $clubname[$i] $gmid club game files \n\n";
	}

	####################################################################
	#
	#  search Local dir for each server $gmid* file.  
	#  If local file not found, or
	#  if local file older (smaller mtime - think DOB) than server version, 
	#  	 ftp->'get' 
	#  else "Who downloaded this game already?"
	#  if json file, run UpdateDBole.pl ?  
	#
	####################################################################

	# found some server file(s) matching $gmid; download to my laptop if not there already;
	# check for newer files on server that have been revised

	foreach my $gmidFile (@serverFileList) {
		next if ($gmidFile =~ /iPhone/i) ; # unneeded file
		next if ($gmidFile =~ /DCR/i) ; # unneeded file

		# extract section
		if ($gmidFile =~ /($gmid.*?)\.HTM/ ) {
			$MAE = substr($1, 6, 1) ; 
			# $section = substr($1, -1) ; # $1 s/b like AA or MA or EA or AB
			$section = substr($1, 7) ; # $1 could be A, B, AA, EE
			$MAEsection = substr($1, 6) ;
			print "\tFound $clubname[$i] $gmid$MAE$section game\n";
		}

		chdir $localDir[$i]      or die 
			"\t\tCouldn't change to local directory $localDir[$i]: $!\n";
		$ftp->lcd($localDir[$i]) or die 
			"\t\tCouldn't change to server directory $localDir[$i]\n";
		opendir $dirHandle[$i], $localDir[$i] or warn 
			"\t\tCan't opendir $localDir[$i]: $!\n";

		# NB. readdir is a one-shot operation.  subsequent calls return nothing.
		# so get all files in a list, then grep that list; do not call readdir
		# repeatedly!
		
		my @allLocal = readdir $dirHandle[$i] ;
		closedir $dirHandle[$i] ;
		@localFileList = grep { /$gmid/ } @allLocal ;

		# auto-escape all the regex nasties that might be in $gmidFile
		my $pattern = quotemeta($gmidFile); 
		my ($localFile) = grep { /^$pattern$/ } @localFileList;

		if (! defined $localFile) { # get file $gmidFile if not present
			print "\tlocal version of $gmidFile not found - ";
			print "'get'ting server file $gmidFile via ftp\n";
			$ftp->get($gmidFile) or warn 
				"\t\tCan't fetch $gmidFile from server: $!\n" ;
		} else { # check if a newer version is available.  get it if so.
		#dbug
			print "\tFound $clubname[$i] local file $gmidFile\n";
			($localmtime) = (stat ($gmidFile))[9] ;
			$servermtime  = $ftp->mdtm($gmidFile) or warn 
				"\t\tCan't get mtime of $gmidFile from $remDir[$i]: $!\n";
			if ($localmtime < $servermtime) {
				$delta    = calcDeltaTime($localmtime, $servermtime) ;
				print "\tlocal $clubname[$i] file $gmidFile is older than server version by $delta. Getting newer.\n";
				$ftp->get($gmidFile) or warn 
					"\t\tCan't fetch $gmidFile from server: $!\n" ;
			}
		}
		my @Updateoutput ;
		if ($gmidFile =~ /json/i) {
			# run UpdateDBole.pl on each json file only if DB has no records from
			# this gmid; otherwise you risk having redundant entries for same game!

			$dbh = DBconnect() ;
			my $MySql = "SELECT GameId FROM events where GameId = \"$gmid$MAEsection\" and club like \"$DBclubname[$i]\"" ;
			print "\n\tquery=$MySql\n" ;
			my @row_ary = $dbh->selectrow_array($MySql);
			if (@row_ary) {
				foreach my $row (@row_ary) {
					print "\tResult: $row\n" ;
					print "\t\tno need to Run $updatecmd on $gmidFile\n\n" ;
				}
			} 
			else { 
				# no entry in DB for this gmid; update the DB with this game
				print "\tResult:\n\tFound empty row from $MySql\nRunning $updatecmd\n";
				print '- ' x 30, "\n";
				@Updateoutput = `$updatecmd $gmidFile` ;
				print @Updateoutput ;
				print '- ' x 30, "\n";
			}
		}
	}


	#
	# detect any updated score ACx or BWS files.  We may need to update the DB.
	# Compare file dates to the beginning of this month, then last month.
	#
	# compare files from THIS month
	print "\tComparing $clubname[$i] file dates from this month: $mm\/$yyyy\n" ;
	my (@local, @localACxFiles, @localBWSFiles) ; # all local files to be compared with server version
	@localACxFiles = grep { /\.AC\w$/ } @allLocal ;
	push (@local, @localACxFiles) ;
	@localBWSFiles = grep { /\.BWS$/ } @allLocal ;
	push (@local, @localBWSFiles) ;
	foreach my $localf (@local) {
		($localmtime) = (stat ($localf))[9] ;
		$servermtime  = $ftp->mdtm($localf) or warn 
			"\t\tCan't get mtime of $localf from $remDir[$i]: $!\n";
		if ($localmtime < $servermtime) {
			$delta    = calcDeltaTime($localmtime, $servermtime) ;
			print "\tlocal $clubname[$i] file $localf is older than server version by $delta. Better check it out.\n";
		}
	}


	# go back one month and compare those files
	$mm-- ; 
	if ($mm == 0) { # mm was Jan.  Last month is Dec = 12
		$mm = 12;
		$yyyy-- ; # go to previous year, too, then
	}
	$mm   = sprintf("%02d", $mm) ;

	print "\tComparing $clubname[$i] file dates from prev month: $mm/$yyyy\n" ;

	($CVdir, $NDdir, $ALdir, $lCVdir, $lNDdir, $lALdir) = setDirs( $mm, $yyyy);

	$ftp->cwd($remDir[$i]) 	 or die 
		"\t\tCouldn't change to server directory $remDir[$i]\n";

	chdir $localDir[$i]    	 or die 
		"\t\tCouldn't change to local directory $localDir[$i]: $!\n";

	$ftp->lcd($localDir[$i]) or die 
		"\t\tCouldn't change to server directory $localDir[$i]\n";

	opendir $dirHandle[$i], $localDir[$i] or warn 
		"\t\tCan't opendir $localDir[$i]: $!\n";

	my @alllastmon = readdir $dirHandle[$i] ;
	closedir $dirHandle[$i] ;

	@local = (); # clear
	@localACxFiles = grep { /\.AC\w$/ } @alllastmon ;
	push (@local, @localACxFiles) ;
	@localBWSFiles = grep { /\.BWS$/ } @alllastmon ;
	push (@local, @localBWSFiles) ;
	foreach my $localf (@local) {
		($localmtime) = (stat ($localf))[9] ;
		if (not defined ($servermtime  = $ftp->mdtm($localf)) ) {
	 		warn "\tLocal $clubname[$i] file $localf not found on server.\n";
			next;
		}
		if ($localmtime < $servermtime) {
			$delta    = calcDeltaTime($localmtime, $servermtime) ;
			print "\tlocal $clubname[$i] file $localf is older than server version by $delta. Better check it out.\n";
		}
	}

	# restore $mm & $yyyy and all of the dir vars
	$mm++ ; 
	if ($mm == 13) { # last month was Dec.  Change back to Jan = '01'.
		$mm = '01';
		$yyyy++ ; # return to this year, too, then
	}
	$mm   = sprintf("%02d", $mm) ;

	($CVdir, $NDdir, $ALdir, $lCVdir, $lNDdir, $lALdir) = setDirs( $mm, $yyyy);

	# Now yer dismissed.
	print '^-' x 30, "^\n\n";

}




if ($dbh) { $dbh->disconnect; } ;
if ($ftp) { $ftp->quit; } ;

sub calcDeltaTime { # display the time difference between 2 file dates
	($localmtime, $servermtime) = @_ ;
	die "Incorrect arguments localmtime=$localmtime servermtime=$servermtime provided to calcDeltaTime\n" 
		if ($localmtime <=0 or $servermtime<=0) ;

# print "localmtime: ",scalar(localtime($localmtime))," servermtime: ",scalar(localtime($servermtime)),"\n";
	my $deltaTime = $servermtime - $localmtime ;

	my $seconds   = $deltaTime % 60 ;

	$deltaTime    = ($deltaTime - $seconds) / 60;
	my $minutes   = $deltaTime % 60 ;

	$deltaTime    = ($deltaTime - $minutes) / 60;
	my $hours     = $deltaTime % 24 ;

	$deltaTime    = ($deltaTime - $hours) / 24;
	my $days      = $deltaTime % 7 ;

	my $weeks     = ($deltaTime - $days) / 7 ;

	$seconds   = sprintf("%02d", $seconds) ;
	$minutes   = sprintf("%02d", $minutes) ;
	$hours     = sprintf("%02d", $hours) ;
	
	my $delta  = $weeks > 0 ? "$weeks weeks," : "";
	$delta    .= $days > 0 ? " $days days, " : "";
	$delta    .= "$hours:$minutes:" . ":$seconds" ;
	# $delta    .= "$hours:$minutes::$seconds" ;
	#                              ^^
	# because $minutes->::<- is a package variable.  Of course it is.

	return $delta ;
}


sub setDirs { # set the 6 dirs according to mm & yyyy
	($mm, $yyyy) = @_ ;
	die "Incorrect arguments mm=$mm yyyy=$yyyy provided to setDirs\n" 
		if ($mm <=0 or $mm>12 or $yyyy<2023 or $yyyy>2050) ;

	$mm   = sprintf("%02d", $mm) ;

	# server dirs
	my $CVdir  = "/public_html/game_scores/Corvallis_results/$yyyy/$mm" ;
	my $NDdir  = "/public_html/game_scores/NewDeal_results/$yyyy/$mm" ;
	my $ALdir  = "/public_html/game_scores/Albany_results/$yyyy/$mm" ;

	# local dirs
	my $lCVdir = 
		"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Corvallis_results/$yyyy/$mm/" ;

	my $lNDdir = 
		"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/NewDeal_results/$yyyy/$mm/" ;

	my $lALdir = 
		"/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Albany_results/$yyyy/$mm/" ;

	return ($CVdir,$NDdir,$ALdir, $lCVdir, $lNDdir, $lALdir);
}

# fruitless exerciese after 4/26 due to CloudFlare access protection
sub getcontent { # provide a URL plus agent; return content of that webpage
	($url, $ua) = @_ ;
	$req = HTTP::Request->new(GET => $url);
	$req->referer("http://acbridge.org");
	if (!$ua) {
		$ua = LWP::UserAgent->new();
	}
	$response = $ua->request($req);
	if ($response->is_error()) {
		$| = 1; # to flush the next line
		printf " %s\n", $response->status_line;
		return ; # empty-handed
	} else {
		$content = $response->content();
		# $bytes = length $content;
		# $count = ($content =~ tr/\n/\n/);
		# printf "%s (%d lines, %d bytes)\n", $response->title(), $count, $bytes;
		return $content ;
	}
}

# fruitless exerciese after 4/26 due to CloudFlare access protection
sub findGameLinks { # provide gmid and webpage content; return line containing gmid, if found
	($escdatestrToFind, $clubcontent) = @_ ;
	@arrayOfLines = split "\n", $clubcontent ;
	return if ! $escdatestrToFind or ! $clubcontent ;
	@gamelist = ();
	while (@arrayOfLines) {
		$line = shift @arrayOfLines ;
		# if ($line =~ /$escdatestrToFind/) {
		if   ($line =~ /$escdatestrToFind/ and $line =~ /BBO/ ) { # occasional TCG fumble
			($href) = $line =~ m/.+?<a href="(.+?)"/ ;
			push (@gamelist, $href) ;
		}
	}
	return @gamelist ;
}

sub DBconnect {
	# get ftp & db credentials from $ps/config.pl

	die "Environment variable ps is not set\n"
		unless defined $ENV{ps} && length $ENV{ps};

	my $config_file = "$ENV{ps}/config.pl";

	my $config = do $config_file;

	die "Could not read $config_file: $@" if $@;
	die "Could not read $config_file: $!" unless defined $config;

	my $name 		 = $config->{db_name};
	my $host 		 = $config->{db_host};
	my $username = $config->{db_user};
	my $password = $config->{db_pass};

	use DBI;
	my $dbh =
	DBI->connect(
		"dbi:mysql:database=$name;host=$host:3306", 
		$username, $password,  
		{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
		) or die "Can't conect to db: $DBI::errstr";
	return $dbh ;
}

# to create other MySQL statements:
#	$sth->prepare(
#		...
#	) or die $dbh->errstr;
#	$sth->execute(
#		...
#	) or die $dbh->errstr;

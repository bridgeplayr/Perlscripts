#!/usr/bin/perl -w
#
# Club calendar creates events from a monthly CSV file containing the event, with a link
# to the game results.  
# But the paths have 2 different file hierarchies - 
# for 2010-2017:
# 	results/2010 ... ->
# for 2018->
# 	Albany_results/2018 ... ->
# 	Corvallis_results/2018 ... ->
# 	NewDeal_results/2020 ... ->

# So each time period must contain links appropriate for the era of the game -
# one for pre-2018 games, and another for post 2017 games. 
#
# Create new CSV file for the club calendar app containing pertinent info from past 
# games played at each club for each month: 
# e.g. AUG2010.CSV
#
# The format of each line must contain these fields: 
#                                                           0 std link, 
# // Unit 477 Bridge Schedule                   M/A/E/L     1 custom link
# // DOW, Club,  Clb, Time,   Game type,  Cost, Event Code, Custom Code, Director, # comment
# 0, Corvallis,  CV,  1:00pm, Unit,       $7,   A,          0,           Jan Boger,#
# where A is a hyperlink like "https://acbridge.org/game_scores/Corvallis_results/2023/09/230919AA.HTM"

# Input HTM files are stored in 2 different file hierarchies - one for 2010-2017
# results/2010/08 ... results/2017/12

# Step 1 - from a cygwin terminal, grep each .TXT game summary file for the relevant fields you'll need to 
# put into each CSV field:
# e.g. from /cygdrive/h/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/results dir,
# grep -i -e event\> -e dir\> -e club\> 201*/*/*.TXT > gamelog.txt

# for games after 2018, cd ../Corvallis_results
# grep -i -e event\> -e dir\> -e club\> 20*/*/*.TXT > Corvgamelog.txt
# and after cd ../Albany_results
# grep -i -e event\> -e dir\> -e club\> 20*/*/*.TXT > Albgamelog.txt
#
# Discard all games after July 2021, when f2f games resumed because there's
# really no need to rewrite Covid-era calendar files - they're pretty accurate; but if you had to:
# for Covid games, must search HTM file since no TXT files created by TCG
# grep -i -e event\&gt -e "mp limits" -e session\&gt -e club\&gt 202*/*/*.HTM > Corvcovidgamelog.txt
# and after cd ../NewDeal_results
# grep -i -e event\&gt -e "mp limits" -e session\&gt -e club\&gt 202*/*/*.HTM > NewDealgamelog.txt
#
# Combine the Corvcovidgamelog.txt with Corvgamelog.txt, which lacks the Covid TCG games.
#
# These produce 3 to 6 lines for each game; e.g.
# 2014/01/140129EA.TXT:EVENT>Wednesday Evening Pairs  |SESSION>Wednesday Eve|SECTION> A N-S
# 2014/01/140129EA.TXT:DIR> Janice Boger    |RATING>Club Masterpoint (100%, 80%, 80% Open)|MOVEMENT>MITCHELL
# 2014/01/140129EA.TXT:AVE>  108.0 |TOP>   8 |MP LIMITS>None/1000/500  |CLUB>Corvallis Duplicate Bridg
# 2014/01/140129EA.TXT:EVENT>Wednesday Evening Pairs  |SESSION>Wednesday Eve|SECTION> A E-W
# 2014/01/140129EA.TXT:DIR> Janice Boger    |RATING>Club Masterpoint (100%, 80%, 80% Open)|MOVEMENT>MITCHELL
# 2014/01/140129EA.TXT:AVE>  108.0 |TOP>   8 |MP LIMITS>None/1000/500  |CLUB>Corvallis Duplicate Bridg
#
# and for covid games,
# 2020/06/200616AA.HTM:EVENT&gt; #9450 Mid-Valley Open Tue 12:15 |SESSION&gt; |SECTION&gt; A N-S
# 2020/06/200616AA.HTM:MP LIMITS&gt; None/917/230 |Corvallis DBC
# 2020/06/200616AA.HTM:EVENT&gt; #9450 Mid-Valley Open Tue 12:15 |SESSION&gt; |SECTION&gt; A E-W
# 2020/06/200616AA.HTM:MP LIMITS&gt; None/917/230 |Corvallis DBC
#
# [Howell (ONE WINNER) games have no separate N-S E-W player sections]
#
#
# Begin
# open readlog file (1 of 3)
# Read a line.
# 	if new month, Open a new CSV file
# 	if new game, get yyyy, mm, MAE, club, MPlimits, Rating (type), director
# 	Try to find the DOW - from SESSION or EVENT
#
# 	If DIR> is blank, see if RATING =~ /Sectional/.  It might be a 299er tournament if March or Nov.
#
#	 Derive club 
#	 	if EVENT =~ /Mid-Valley/ club name follows MP LIMITS&gt; ...|
#	 	else club =~ /CLUB>/ which may be club # or club name!
#	 Derive type (open, online, 99er, 299er, 199er, 750, Unit, Swiss, class, practice, Sectional) from Rating
#	  	type = 'online' if club /Mid-Valley/
#	   elsif MPlimits[0] =~ /none/i then type = open
#	   elsif MAE =~ /AB/ or /EB/ and EVENT =~ 99er, 199er, 299er, NLM, or 750 depending on MPLimits
#  Get time of event
#		if club =~ /Mid-Valley/ time is embedded in EVENT&gt;
#   else guess start time knowing club & MAE
#  Get cost of event
#  Wait - for past games, who cares? !!
#   cost = $4 before 2018 (?); 
#   	> 2018, <2020 cost=$5; 
#   	> 2020, <2022 Corv cost=$6, Alb cost=$5; 
#   	> 2022 Corv=$7; 
#   	> 2023, Alb=$7
# 	Create link to results
#
# 	if EOF, close gamelog
# end read this gamelog loop; next gamelog
#

use strict;
use FindBin;
use lib $FindBin::Bin;

use Config;
use Time::Local;


my $VERSTR = '1.0';
# version history
# 1.0 initial release
#
my ($gamelog, $ofname) ;
$gamelog = $ARGV[0]  ;

#if ( not -s $gamelog ) {
	open (GMLOG, $gamelog) or die "\"$gamelog\": $!\n\n";
#}

my ($prevfn, $thisfn, $yyyy, $prevmonth, $thismonth, $dd, $currentcsvdaynum, $MMM, $MAEsection, $MAE, $section, $event, $session, $sttime,
	  $weekday, $period, $mplimitstr, @mplims, $club, $clb, $dir, $rating, $clubno, $game) ;
# my $resultsPath = 'https://acbridge.org/game_scores/results/' ; # Unix-style path
my $resultsPath = 'https://acbridge.org/game_scores/' ; # Unix-style path
my $resultsFile ;
my $type = '' ;

$ofname = '' ;
my $ofdir  = 'C:\\Caledit\\CSVDATA\\save\\' ; # MSwindows-style path

$prevmonth = $thismonth = 0 ;
$prevfn    = $thisfn    = '' ; # this is how we know we're done gathering info for a game

my $cost = "-" ; # probably ok up to 2018

while (<GMLOG>) {
	my $line = $_ ;

	# if we derived the GMLOG by reading HTM, the expected '>' may be changed to the html string '&gt;', so change 
	# it back to '>' so our matches will work
	$line =~ s/&gt;/>/g ;

	my $thisMAEsection ;
	($thisfn, $yyyy, $thismonth, $thisMAEsection) = $line =~ /^(.+?\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?/ ;
	# print "top:   $thisfn\n";

	# debug
	# next if ($yyyy ne "2017")  ;
	# next unless ($thismonth eq "11" and $yyyy eq "2022" ) ;

	# open the CSV file if this is the first line, but don't write anything yet
	if (!$prevfn) { # if first read, open CSV file
		$MMM = monthMMM($thismonth) ;
		$ofname = $ofdir . uc $MMM . $yyyy . '.CSV' ;
		open (CSV, '>', $ofname) or warn "$ofname: $!\n\n";
		$prevfn = $thisfn ; # update prevfn (redundantly)
		$currentcsvdaynum = 1 ; # set day 1 in new file
	} else { 

		# if a new game, write to CSV file, then reinit vars, and if new month too, close this month, open next month

		my $nextdd = substr($thisMAEsection,4,2) ; # dd is 4th & 5th chars
		$nextdd =~ s/^0// ; # strip leading zero

		if ($thisfn ne $prevfn) { # if we have new game 
			# check if we skipped any days with no game offerings - they need an entry.  Yuck.
			print "current csv day $currentcsvdaynum currentdd =$dd nextdd=$nextdd\n\tprevfn $prevfn \n\tcurrfn $thisfn\n" ;

			if ($rating =~ /sectional/i ) { 
				$type = 'Sectional'; 
				if (!$club) { $club = 'Albany'; $clb = 'AL' ; }
			}

			# assure $dir
			if (!$dir) {
				$dir = 'Dick Jarvinen' if ( ($clb eq 'ND' ) and ($weekday =~ /mon/i) ) ;
			} else {
				$dir =~ s/\s*$// ;
			}

			# establish start time.  Conflicting indicators abound.  Albany Thursday game started at noon, but
			# of course, sometimes the game file was opened before noon, which leads to MAE=M.  Sometimes the
			# EVENT name was "Thursday Morning Pairs", yet SESSION was "Thursday aft"!  
			# Solution: Albany Thursday games have a 12pm start time always.
			# Actually, these are past games.  Who cares when they started?  Just put 'Morn" or 'Aft' or 'Eve'
			# based on $MAE.
			#$period = '?' if !$period ;
			#if (!$sttime ) {
			#	if ($period =~/mor/i or $event =~ /mor/i or $session =~ /mor/i ) { $sttime = '10am'; $MAE = 'M' ;} 
			#	elsif ($period =~/aft/i or $event =~ /aft/i or $session =~ /aft/i ) { $sttime = '1pm'; $MAE = 'A' ;}
			#	elsif ($period =~/eve/i or $event =~ /eve/i or $session =~ /eve/i ) { $sttime = '7pm'; $MAE = 'E' ;} 
			#	else {
			#		print "No time info: file: $prevfn Take a guess - like 1pm or 10am or 7pm\n";
			#		my $ans = <STDIN> ;
			#		($sttime) = $ans =~ /[\w\d]+/ ; # eliminate the unwanted CR
			#	}
			#}
			$sttime = $MAE eq 'M' ? 'Morn' :
									$MAE eq 'A' ? 'Aft' :
										$MAE eq 'E' ? 'Eve' :
											$MAE eq 'B' ? 'Aft' : '?' ; # B is usually Sun Swiss "both" morn & aft

			# at beginning of month, make entries for days skipped
			if ($currentcsvdaynum == 1 and $dd > 1 ) {
				while ($dd > $currentcsvdaynum ) {
					print "wrote: $currentcsvdaynum\n"; 
					print CSV "$currentcsvdaynum\n"; 
					$currentcsvdaynum++;
				}
			}
			
			# leave blank - who cares?
			#if ($yyyy <= "2019" ) {
			#	$cost = $clb eq 'AL' ? '$4' : '$5' ; 
			#} elsif ($yyyy < "2021" ) {
			#	$cost = $clb eq 'AL' ? '$5' : '$6' ; 
			#} elsif ($yyyy eq "2022") {
			#	$cost = $clb eq 'AL' ? '$6' : '$7' ; 
			#} elsif ($yyyy > "2023" ) {
			#	$cost = $clb eq 'AL' ? '$7' : '$7' ; 
			#}

			$type = 'Online' if $event =~ /Mid-Valley/i ; 
			$rating = '' if $rating =~ /club rating point/i ;
			# if ($type eq 'Online' ) { $cost = '$5';}

			# write prev game info to CSV, then reinitialize vars
			my $cc = $section eq 'B' ? 'B' : 0 ;
			print "wrote: $dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n\n" ;
			print CSV "$dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n" ;
			$currentcsvdaynum = $nextdd if $nextdd > $currentcsvdaynum; # be careful at end of month
			
			while (($nextdd > $dd+1) and ($thismonth eq $prevmonth) ) { # avoid rewriting all days at end of month
				$dd++;
				print "wrote: $dd\n"; 
				print CSV "$dd\n"; 
			}

			# Additionally, if new month, close prev month; update prevmonth; open new CSV

			if ($thismonth ne $prevmonth) { # start a new month CSV
				# $currentcsvdaynum -= 2; # subtract the day increment if a new month
				# check if we missed any days at end of month with no game offerings - they need an entry.  Yuck.
				my $lastdayofmonth = lastdayofmonth($prevmonth, $yyyy) ; # avoid day 0
				print "current day in month $prevmonth is $currentcsvdaynum. Month $prevmonth has $lastdayofmonth days\n";
				while ($currentcsvdaynum < $lastdayofmonth ) {
					$currentcsvdaynum++; 
					print "wrote: $currentcsvdaynum\n\n"; 
					print CSV "$currentcsvdaynum\n"; 
				}
				close CSV or warn "\"$ofname\": $!\n\n";
				$prevmonth = $thismonth ; # update prevmonth (redundantly)
				$MMM = monthMMM($thismonth) ;
				$ofname = $ofdir . $MMM . $yyyy . '.CSV' ;
				print "\t\topening $MMM$yyyy\.CSV\n";
				open (CSV, '>', $ofname) or warn "$ofname: $!\n\n";
				$currentcsvdaynum = 1 ; # set day 1 in new file
			}

			# reinitialization
			$MMM = $MAEsection = $MAE = $section = $event = $session = $sttime = $weekday = $period = $mplimitstr = $club = $clb =
			$dir = $rating = $clubno = $game = $type = '' ;
			@mplims = () ;
			$yyyy = $dd = 0;

		}
	}

	# start gathering info from 3 matches: 'EVENT>' 'RATING>' 'MP LIMITS>' common to TCG as well as ACBLmerge results


	##################################################
	#                    EVENT> 										 #
	##################################################
	

	if ($line =~ /EVENT>/) {
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $event, $session) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:EVENT>(.*?)\s*\|SESSION>(.*?)\s*\|/ ;
			#                                                        :EVENT>Open Pairs   |SESSION>Thursday Aft |SECTION> A


		if (! $thisfn) { # match failed. Must be pairs - try without SESSION
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $event) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:EVENT>(.*?)\s*\|/ ;
				# $session = '' ;
		}

		$period = $weekday = '?' ;
		$prevmonth = $thismonth ;
		$resultsFile = $resultsPath . $thisfn . '.HTM' ;
		$MAE     = substr($MAEsection, 6, 1) ; # 7th char is MAE
		$section = substr($MAEsection, 7) ; # 8th+ char is section(s)
		if ($session =~ /(\w+)\s+(\w+)/) { # |SESSION>Friday Morn    or    BBO: |SESSION>Redz or |SESSION>Nite
			$weekday = $1 ;
			$period  = $2 ;
			if    ($period =~ /aft/i ) { $sttime = '1:00ish' ; }
			elsif ($period =~ /mor/i ) { $sttime = '10:00am' ; }
			elsif ($period =~ /eve/i ) { $sttime = '7ish' ; }

		# if $session null, match on $event - there are 2 kinds:
			#ACBLmerge style: "EVENT>Friday Evening Pairs" but instead of pairs was HS-pairs which is a team game
			#BBO style:       "EVENT> #57572 Mid-Valley Open Thur 1:00"

		} elsif ($event =~ /#/ ) {                    #57572  Mid-Valley   Open   Thur      1:00
			($session, $weekday, $sttime) = $event =~ /(#\d+)\s+Mid-Valley\s+\w+\s+(\w+)\s+(\d+:\d+)/ ;
		} else {        #   "EVENT>Friday Evening Pairs"
			($weekday, $period) = $event =~ /^(\w+)\s+(\w+)/ ;
			if    ($period =~ /aft/i ) { $sttime = '1:00ish' ; }
			elsif ($period =~ /mor/i ) { $sttime = '10:00am' ; }
			elsif ($period =~ /eve/i ) { $sttime = '7ish' ; }
		}

		$prevfn    = $thisfn ; ## ??

		$dd = substr($MAEsection,4,2) ; # dd is 5th & 6th chars
		$dd =~ s/^0// ; # strip leading zero
		if ($club =~ /Corvallis/i ) { $club = 'Corvallis'; $clb = 'CV'; }
		if ($club =~ /Albany/i    ) { $club = 'Albany'   ; $clb = 'AL'; }
		if ($club =~ /NewDeal/i   ) { $club = 'NewDeal'  ; $clb = 'ND'; }
		print "EVENT: $thisfn, $yyyy, $thismonth, $MAEsection, $club club, $event, period $weekday $period, time $sttime, session $session\n";
	}

	# acquire $rating, $dir, maybe $game 

	##################################################
	#                   RATING> 										 #
	##################################################

	# BBO style:     SITE> BBO|RATING>Silver Linings Week |MOVEMENT>Barometer:MITCHELL
	# Merge style:   DIR> Mary Alice Sevil|RATING>Club Masterpoint (50% Open)  |GAME>WIN-LOSS 
	#     or         DIR> Dick Jarvinen   |RATING>STAC, CLUB>138248            |MOVEMENT>MITCHELL

	if ($line =~ /RATING>/) { # start with Merge style
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $dir, $rating ) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:DIR>(.+?)\s*\|RATING>(.+?)\s*\|MOVEMENT>/ ;
		if (!$thisfn) { # if match failed. try with GAME> instead of MOVEMENT>
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $dir, $rating, $game) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:DIR>(.+?)\s*\|RATING>(.+?)\s*\|GAME>(.*)/ ;
			$type = 'Teams' if $game ;
		}
		if (!$thisfn) { # match still failed. must be BBO - retry without DIR> 
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $rating ) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:SITE>.+?\|RATING>(.+?)\s*\|/ ;
			$dir = 'BBO' ; # mebbe change later if ambition kicks up
		}

		if ($game) { $type = 'Teams' ;} # Presence of 'GAME>' means a team game - HS, or Swiss, etc. 

		$prevfn    = $thisfn ; ## ??

		$game = '' if (! $game ) ;
		$rating = '' if (not defined $rating or $rating =~ /club masterpoint/i) ;
		$rating =~ s/,\s+CLUB>\d+//i ; # remove trailing info

		$dd = substr($MAEsection,4,2) ; # dd is 5th & 6th chars
		$dd =~ s/^0// ; # strip leading zero
		if ($club =~ /Corvallis/i ) { $club = 'Corvallis'; $clb = 'CV'; }
		if ($club =~ /Albany/i    ) { $club = 'Albany'   ; $clb = 'AL'; }
		print "DIR: $dir, $club club, $rating, $game\n";

	}

	# acquire $mplimitstr which helps determine when $type (open, 499er, 299er, 99er ...)

	##################################################
	#                  MP LIMITS>									 	 #
	##################################################

	# BBO style:     MP LIMITS> None/1144/607 |Corvallis New Deal Bridge Club
	# Merge style:   AVE>  108.0 |TOP>   9 |MP LIMITS>None/2000/300  |CLUB>Corvallis Duplicate Bridg
	#     or         ROUNDS> 4 |BDS/RD>  6 |MP LIMITS>None/1200/800  |CLUB>Corvallis Duplicate Bridg

	if ($line =~ /MP LIMITS/) {
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $mplimitstr) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.[:>.\w\s\/|]+?MP LIMITS>(.+?)\s*\|/ ;

		$prevfn    = $thisfn ; ## ??

		$dd = substr($MAEsection,4,2) ; # dd is 5th & 6th chars
		$dd =~ s/^0// ; # strip leading zero
		if ($club =~ /Corvallis/i ) { $club = 'Corvallis'; $clb = 'CV'; }
		if ($club =~ /Albany/i    ) { $club = 'Albany'   ; $clb = 'AL'; }
		print "MP LIMITS: $mplimitstr, club: $club\n";

		if ($mplimitstr =~ /\// ) { # strat could be simply "None" or "100"
			@mplims = split '/', $mplimitstr ;
		} else {
			$mplims[0] = $mplimitstr ;
		} 

		if ($type ne 'Teams') { # if not teams
			if ($mplims[0] =~ /none/i ) {$type = 'Open' ; }
			elsif ($mplims[0] <=  51 )  {$type = '49er' ; }
			elsif ($mplims[0] <= 101 )  {$type = '99er' ; }
			elsif ($mplims[0] <= 201 )  {$type = '199er' ; }
			elsif ($mplims[0] <= 301 )  {$type = '299er' ; }
			elsif ($mplims[0] <= 501 )  {$type = '499er' ; }
			elsif ($mplims[0] <= 751 )  {$type = '750' ; }
		}

	}

	# exit if $yyyy eq "2012"  ;

}

# always pending game when file closes
# so write prev game info to CSV

	my $cc = $section eq 'B' ? 'B' : 0 ;
	print "wrote: $dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n\n" ;
	print CSV "$dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n" ;
	$currentcsvdaynum = $dd ;

	exit ;

sub monthMMM {
  # Returns three letter month abbreviation for month number (1-12)
  my ($mon) = @_;
  warn "monthMMM--$mon Month number must be in range 1-12." if !defined $mon || $mon < 1 || $mon > 12;
  my @mmm = ('JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'); 
  return $mmm[$mon-1];
}

sub lastdayofmonth {
  # Returns numeric value of the last day in a numeric month (1-12) in 4-digit year $yyyy
  my ($mon, $yyyy) = @_;
  die "lastdayofmonth--$mon: Month number must be in range 1-12." if !defined $mon || $mon < 1 || $mon > 12;
               # Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec 
	$mon-- ; # array indexes from 0 ...
	my @lastday = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31) ;
	my $lday = $lastday[$mon] ;

	if ($mon == 1) {
		$lday++ if ( ($yyyy == 2012) or ($yyyy == 2016) or ($yyyy == 2020) ) ;
	}
	return $lastday[$mon] ;
}

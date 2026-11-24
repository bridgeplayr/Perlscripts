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

my $cost = "\$4" ; # probably ok up to 2018

while (<GMLOG>) {
	my $line = $_ ;

	# if we derived the GMLOG by reading HTM, the expected '>' may be changed to the html string '&gt;', so change 
	# it back to '>' so our matches will work
	$line =~ s/&gt;/>/g ;

	my $thisMAEsection ;
	($thisfn, $yyyy, $thismonth, $thisMAEsection) = $line =~ /^(.+?\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?/ ;
	# print "top:   $thisfn\n";

	# next if ($yyyy ne "2017")  ;
	# next if ($thismonth ne "01") ;

	# open the CSV file if this is the first line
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

			# check vars before writing to CSV

			if (! $club or $club =~ /^\s+$/ ) { # if undefined, or all whitespace
				if ($gamelog =~ /alb/i) {$club = 'Albany'; $clb = 'AL' ; }
				elsif ($gamelog =~ /cor/i) {$club = 'Corvallis'; $clb = 'CB' ; }
				else {
					print "No club info: file: $prevfn Take a guess A(lbany) or C(orvallis)\n";
					my $ans = <STDIN> ;
					if (substr($ans,0,1) =~ /a/i ) {
						$club = 'Albany'; $clb = 'AL';
					} elsif (substr($ans,0,1) =~ /c/i ) { 
						$club = 'Corvallis'; $clb = 'CV';
					}
				}
			}

			# do these checks on prev game when starting new game
			if (!$type) { # if teams, $type is not yet assigned
				if ($mplims[0] =~ /none/i ) { $type = 'Open' ; }
				if ($rating =~ /unit/i )    { $type = 'Unit' ; }
				elsif ($rating =~ /stac/i ) { $type = 'STaC' ; }
				if ($section eq 'B' or ($event =~ /mor/i and $club eq 'Albany') ) { # Corv section B, or Alb Wed morning
					if ($mplims[0] =~ /none/i ) { $type = 'Open' ; }
					elsif ($mplims[0] <= 100 )  { $type = '99er' ; }
					elsif ($mplims[0] <= 200 )  {$type = '199er' ; }
					elsif ($mplims[0] <= 300 )  {$type = '299er' ; }
					elsif ($mplims[0] <= 500 )  {$type = '499er' ; }
					elsif ($mplims[0] <= 750 )  {$type = '750' ; }
				}
			}
			# if ($event =~ /swiss/i or !$session) {$type = 'Teams';} # team games have blank 'SESSION' field
			if ($rating =~ /sectional/i ) { $type = 'Sectional'; $club = 'Albany'; $clb = 'AL' ; }

			$sttime = '' ; # check again after below

			# establish start time.  Conflicting indicators abound.  Albany Thursday game started at noon, but
			# of course, sometimes the game file was opened before noon, which leads to MAE=M.  Sometimes the
			# EVENT name was "Thursday Morning Pairs", yet SESSION was "Thursday aft"!  
			# Solution: Albany Thursday games have a 12pm start time always.
			$period = '?' if !$period ;
			if ($period =~/mor/i or $event =~ /mor/i or $session =~ /mor/i ) { $sttime = '10am'; $MAE = 'M' ;} # can overwrite 
			if ($period =~/aft/i or $event =~ /aft/i or $session =~ /aft/i ) { $sttime = '1pm'; $MAE = 'A' ;} # can overwrite 
			if ($period =~/eve/i or $event =~ /eve/i or $session =~ /eve/i ) { $sttime = '7pm'; $MAE = 'E' ;} # can overwrite for 6:30pm, but who cares now?

			if (!$sttime) {
				if ($MAE eq 'A') {$sttime = '1pm' ; } # last guess
				elsif ($MAE eq 'E') {$sttime = '7pm' ; } # last guess
				elsif ($MAE eq 'M') {$sttime = '10am' ; } # last guess
				elsif ($event =~ /sund/i and $session =~ /eve/i and $club eq 'Corvallis') { $sttime = '6:30pm' ; }  # fast pairs
				elsif ($event =~ /sund/i and $club eq 'Corvallis' and $rating =~ /unit/i ) { $sttime = '1pm' ; } # unit game
				elsif ($event =~ /mond/i and $club eq 'Albany') { $sttime = '12pm' ; }
				elsif ($event =~ /mond/i and $club eq 'Corvallis') { $sttime = '6:45pm' ; }
				elsif ($event =~ /tues/i and $club eq 'Albany') { $sttime = '7pm' ; }
				elsif ($event =~ /tues/i and $club eq 'Corvallis') { $sttime = '1pm' ; }
				elsif ($event =~ /wed/i and $club eq 'Corvallis') { $sttime = '7pm' ; }
				elsif ( ($event =~ /wed/i or $event =~ /master/i or $session =~ /wednesday mor/i) and $club eq 'Albany') { $sttime = '10am' ; }
				elsif ($event =~ /thurs/i and $club eq 'Albany') { $sttime = '12pm' ; }
				elsif ( ($event =~ /fri/i or $event =~ /bagel/i ) and $club eq 'Corvallis' and $session =~ /morn/i) { $sttime = '10am' ; }
				elsif ($event =~ /fri/i and $club eq 'Corvallis' and $session =~ /friday eve/i) { $sttime = '6:30pm' ; }
			}

			if (! $sttime) {
				print "No time info: file: $prevfn Take a guess - like 1pm or 10am or 7pm\n";
				my $ans = <STDIN> ;
				($sttime) = $ans =~ /[\w\d]+/ ; # eliminate the unwanted CR
			}

			# at beginning of month, make entries for days skipped
			if ($currentcsvdaynum == 1 ) {
				while ($dd > $currentcsvdaynum ) {
					print "wrote: $currentcsvdaynum\n"; 
					print CSV "$currentcsvdaynum\n"; 
					$currentcsvdaynum++;
				}
			}
			
			if ($yyyy <= "2019" ) {
				$cost = $clb eq 'AL' ? '$4' : '$5' ; 
			} elsif ($yyyy < "2021" ) {
				$cost = $clb eq 'AL' ? '$5' : '$6' ; 
			} else {
				$cost = $clb eq 'AL' ? '$6' : '$7' ; 
			}

			# write prev game info to CSV, then reinitialize vars
			my $cc = $section eq 'B' ? 'B' : 0 ;
			print "wrote: $dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n\n" ;
			print CSV "$dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n" ;
			$currentcsvdaynum = $dd ;
			
			if ($currentcsvdaynum >= 1) {
				while ($nextdd > $currentcsvdaynum+1 ) {
					$currentcsvdaynum++;
					print "wrote: $currentcsvdaynum\n"; 
					print CSV "$currentcsvdaynum\n"; 
				}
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

	# start gathering info

	if ($line =~ /EVENT>/) {
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $event, $session) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:EVENT>(.*?)\s*\|SESSION>(.*?)\|/ ;

		if (! $thisfn) { # match failed.  try without SESSION
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $event) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:EVENT>(.*?)\s*\|/ ;
			$session = '' ;
		}

		$period = $weekday = '?' ;
		$prevfn    = $thisfn ;
		$prevmonth = $thismonth ;
		$resultsFile = $resultsPath . $thisfn . '.HTM' ;
		$MAE     = substr($MAEsection, 6, 1) ; # 7th char is MAE
		$section = substr($MAEsection, 7) ; # 8th+ char is section(s)
		if ($session) {
			# ($weekday) = $session =~ /(\w+)/ ;
			($weekday, $period)  = $session =~ /^(\w+)\s(\w+)/ ;
			# does period match MAE ?
		} else { # if session absent, check event
			($weekday, $period) = $event =~ /^(\w+)\s(\w+)/ ;
			# ($period)  = $event =~ /^\w+\s+(\w+)/ ; # Aft, Morn, Eve
		}

		$prevfn    = $thisfn ; ## ??

		$dd = substr($MAEsection,4,2) ; # dd is 5th & 6th chars
		$dd =~ s/^0// ; # strip leading zero
		if ($club =~ /Corvallis/i ) { $club = 'Corvallis'; $clb = 'CV'; }
		if ($club =~ /Albany/i    ) { $club = 'Albany'   ; $clb = 'AL'; }
		print "EVENT: $thisfn, $yyyy, $thismonth, $MAEsection, $club club, $event, period $period, session $session\n";
	}
	if ($line =~ /DIR>/) {
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $dir, $rating ) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:DIR>\s+(.+?)\|RATING>(.+?)\s*\|MOVEMENT>/ ;
		if (!$thisfn) { # match failed. try with GAME> instead of MOVEMENT>
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $dir, $rating, $game) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:DIR>\s+(.+?)\|RATING>(.+?)\s*\|GAME>(.*)/ ;
		}
		if ($game) { $type = 'Teams' ;} # Presence of 'GAME>' means a team game - HS, or Swiss, etc. 

		if (!$thisfn) { # match failed. try with no GAME> 
			($thisfn, $club, $yyyy, $thismonth, $MAEsection, $dir, $rating) = 
				$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.\w+?:DIR>\s+(.+?)\|RATING>(.+?)\s*\|/ ;
		}

		$prevfn    = $thisfn ; ## ??

		$dir =~ s/\s*$// ;
		$game = '' if (! $game ) ;
		$rating = '' if (not defined $rating or $rating =~ /club masterpoint/i) ;

		$dd = substr($MAEsection,4,2) ; # dd is 5th & 6th chars
		$dd =~ s/^0// ; # strip leading zero
		if ($club =~ /Corvallis/i ) { $club = 'Corvallis'; $clb = 'CV'; }
		if ($club =~ /Albany/i    ) { $club = 'Albany'   ; $clb = 'AL'; }
		print "DIR: $dir, $club club, $rating, $game\n";

	}
	if ($line =~ /MP LIMITS/) {
		($thisfn, $club, $yyyy, $thismonth, $MAEsection, $mplimitstr) = 
			$line =~ /^((.+?)\/(\d{4})\/(\d{2})\/(\d{6}\w{2,}))\.[:>.\w\s\/|]+?MP LIMITS>(.+?)\s*\|CLUB>/ ;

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
		# could eliminate this next block for 2018 and after games
		if (! $club or $club =~ /^\s+$/ ) { # if undefined, or all whitespace
			print "\tfixing missing CLUB> weekday=$weekday period=$period\n";
			if ($rating =~ /CLUB>/ ) { # STaC games include club# following CLUB>
				($clubno) = $rating =~ /CLUB>(\d+)/ ;
				$club = $clubno == 138248 ? "Corvallis" : $clubno == 196253 ? "Albany" : 'club?';
				$clb  = $club eq 'Corvallis' ? 'CV' : $club eq 'Albany' ? 'AL' : 'clb?' ;
			} elsif ($rating =~ /sectional/i ) {
				$club = "Albany" ;
				$clb  = 'AL' ;
			} elsif ($weekday =~ /mon/i ) { $club = 'Albany' ; $clb = 'AL' ;}
			elsif ($weekday =~ /tues/i and $period =~ /aft/i ) { $club = 'Corvallis' ; $clb = 'CV' ;}
			elsif ($weekday =~ /tues/i and $period =~ /eve/i ) { $club = 'Albany' ; $clb = 'AL' ;}
			elsif ($weekday =~ /wed/i and $period =~ /mor/i ) { $club = 'Albany' ; $clb = 'AL' ;}
			elsif ($weekday =~ /wed/i and $period =~ /aft/i ) { $club = 'Corvallis' ; $clb = 'CV' ;}
			elsif ($weekday =~ /wed/i and $period =~ /eve/i ) { $club = 'Corvallis' ; $clb = 'CV' ;}
			elsif ($weekday =~ /thu/i ) { $club = 'Albany' ; $clb = 'AL' ;}
			elsif ($weekday =~ /fri/i ) { $club = 'Corvallis' ; $clb = 'CV' ;}
		}

		if (!$type) { # if not teams
			if ($mplims[0] =~ /none/i ) { $type = 'Open' ; }
			elsif ($mplims[0] <= 100 )  { $type = '99er' ; }
			elsif ($mplims[0] <= 200 )  {$type = '199er' ; }
			elsif ($mplims[0] <= 300 )  {$type = '299er' ; }
			elsif ($mplims[0] <= 500 )  {$type = '499er' ; }
			elsif ($mplims[0] <= 750 )  {$type = '750' ; }
		}

	}

	# exit if $yyyy eq "2012"  ;

}

# if pending game when file closed
#if ($thisfn ne $prevfn) { # if we have new game 
# write prev game info to CSV, then reinitialize vars

	if ($period =~/mor/i or $event =~ /mor/i or $session =~ /mor/i ) { $sttime = '10am'; $MAE = 'M' ;} # can overwrite 
	if ($period =~/aft/i or $event =~ /aft/i or $session =~ /aft/i ) { $sttime = '1pm'; $MAE = 'A' ;} # can overwrite 
	if ($period =~/eve/i or $event =~ /eve/i or $session =~ /eve/i ) { $sttime = '7pm'; $MAE = 'E' ;} # can overwrite for 6:30pm, but who cares now?

	my $cc = $section eq 'B' ? 'B' : 0 ;
	print "wrote: $dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n\n" ;
	print CSV "$dd,$club,$clb,$sttime,$type,$cost,$resultsFile,$MAE,$cc,$dir,# $rating\n" ;
	$currentcsvdaynum = $dd ;
#}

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

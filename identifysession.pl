#!/usr/bin/perl -w
#
use Time::Local ;
use POSIX;

my $dom      = (localtime)[3]  ; # no offset req'd
my $weekday  = (Sun,Mon,Tue,Wed,Thu,Fri,Sat)[(localtime)[6]] ;
my $mon      = (localtime)[4] ;
my $monname  = (Jan,Feb,Mar,Apr,June,July,Aug,Sep,Oct,Nov,Dec)[$mon] ;
my $year     = (localtime)[5] + 1900 ;
my $yr       = (localtime)[5] - 100 ; # convert to 2 digit year
my $hr       = (localtime)[2] ; # hour

if ( $hr<11 ) { # up to 10:59
	$MAE = 'M' ;
} elsif ($hr<17 ) { # up to 16:59
	$MAE = 'A';
} else { $MAE = 'E'} # after 5pm

my $weeklyrepetition = ceil ($dom / 7) ; # 1st, 2nd, 3rd etc

print "today is $monname $dom, $year, the $weeklyrepetition",  
$weeklyrepetition == 1 ? "st" :
$weeklyrepetition == 2 ? "nd" : 
$weeklyrepetition == 3 ? "rd" :
$weeklyrepetition >3 ? "th":"", 
" $weekday of $monname\n" ;

# experiment
#my $feb7 = timelocal(0,0,0,28,1,118);

#$dom      = (localtime ($feb7))[3]  ; # no offset req'd
#$weekday  = (Sun,Mon,Tue,Wed,Thu,Fri,Sat)[(localtime ($feb7))[6]] ;
#$mon      = (localtime ($feb7))[4] ;
#$monname  = (Jan,Feb,Mar,Apr,June,July,Aug,Sep,Oct,Nov,Dec)[(localtime ($feb7))[4]] ;
#$year     = (localtime ($feb7))[5] + 1900 ;
#$yr       = (localtime ($feb7))[5] - 100 ; # convert to 2 digit year

#$weeklyrepetition = ceil ($dom / 7) ; # 1st, 2nd, 3rd etc

#print "today is $monname $dom, $year, the $weeklyrepetition",  
#$weeklyrepetition == 1 ? "st" :
#$weeklyrepetition == 2 ? "nd" : 
#$weeklyrepetition == 3 ? "rd" :
#$weeklyrepetition >3 ? "th":"", 
#" $weekday of $monname\n" ;

# find previous 6 months worth of dates for this day-of-the-week
#
# e.g. weekday of prev week of this month = $dom - 7 if $dom%7 > 1; otherwise
# $mon-- & prev $dom = $ldom($mon) - $dom%7

my @PrevGameDates;
my $PrevDatesCount = 0;
my ($dd, $mm);
my @ldom = (31,$yr%4==0?29:28,31,30,31,30,31,31,30,31,30,31) ; #last day of the month

# search backward from Tues aft 1/16/18
$dom = 23;
$MAE = "A";
$mon =  0; # 0=Jan
$yr  = 18;
do {
	if (1 <= $dom - 7 ) {
		$dom = $dom - 7;
		push @PrevGameDates, $yr.(sprintf "%02d",$mon+1).(sprintf "%02d",$dom).$MAE;
		$PrevDatesCount++;
	} else { # dom was in first week of month; go to prev month
		if (1 <= $mon) {
			$mon--; 
			# print "dom=$dom dom % 7=",$dom%7," ldom[$mon]=$ldom[$mon]\n";
			$dom = $ldom[$mon] + $dom - 7 ;
			push @PrevGameDates, $yr.(sprintf "%02d",$mon+1).(sprintf "%02d",$dom).$MAE;
			$PrevDatesCount++;
		} else { # $mon was 0 ; prev $mon=11
			$mon = 11; $yr-- ;
			$dom = $ldom[$mon] + $dom - 7 ;
			push @PrevGameDates, $yr.(sprintf "%02d",$mon+1).(sprintf "%02d",$dom).$MAE;
			$PrevDatesCount++;
		}
	}
} until $PrevDatesCount == 25;
#foreach my $date (@PrevGameDates) {
#	print "$date\t";
#}
print ""; print "";

my %mps ;
open (MP, "..\\tmp\\mplistwnames.csv") or die "$!";
my $hdr = <MP> ; # first record is header of columns
while (<MP>) {
	chomp;
	(my $pnum, my $pname, my $mps) = split /,/;
	if ($pname =~ /" Charles Baker/ ) {
		# print "pnum=$pnum, pname=$pname mps=$mps\n";
		($mps) =$_ =~ /.*,([\d\.]+)$/;
		# print "pname=$pname improved mps=$mps\n";
	}
	$mps = int $mps;
	$mps{$pnum} = $mps;
}
# print "pnum =7889224, mps =$mps{'7889224'}\n";

my @playerfiles = glob ("..\\tmp\\1*pairs\.csv") ;
my @eventfiles  = glob ("..\\tmp\\1*event\.csv") ;
my $GameId;
my %eventplayer;
my %orderednames;
my %sections ;
# print "Prev events:\n", join "\n", @PrevGameDates, "\n" ;

# assume we stored the pairs from those listed events as
# section, pname1, pnum1, pname2, pnum2
# eventplayer = ( $pnum 		=> 
# 									'section' => $section 
# 									'name' 		=> $myname
#										$pardnum  => 
# 											'pardname'=> $pardname
# 											'count'   => how often $pnum & $pardnum played
# 															 		 together in this recurring event )
#                       'flt'     => pair strat when playing together
# orderednames = ( $lname =>
# 										$fullname =>
# 												'pnum' 		=> $pnum
# 												'count'   => number of times played in this event
# 												'section' => $section )
my %event;
foreach my $csv (@eventfiles) {
	open (ER, $csv) or die "$_";
	my $hdr = <ER> ; # first record is header of columns
	# print "Headers\n$hdr\n";
	while (<ER>) {
		chomp;
		my ($stratstring, $mpstring);
		if ( m/(.*?),"\s*(\w)","\s*(.*?)","\s*(.*?)","\s*(.*?)","\s*(\w+)"$/ ) {
			$GameId=$1; my $section=$2; my $max_mp1=$3; my $max_mp2=$4; my $max_mp3=$5; my $strats=$6;
			$stratstring = join "/" , (split //, $strats);
			$mpstring = "$max_mp1/$max_mp2/$max_mp3" ;
			# print "GameId:$GameId section:$section strats: $stratstring mplimits: $mpstring\n";
			@{$event{$GameId}{$section}} = ($stratstring, $mpstring);
		}
	}
}

foreach my $csv (@playerfiles) {
	open (PR, $csv) or die "$_";
	my $hdr = <PR> ; # first record is header of columns
	# print "Headers\n$hdr\n";
	while (<PR>) {
		chomp;
		if ( m/(.*?),"\s*(.*?)",(\d{7}),"\s*(.*?)",(\d{7}),"\s*(\w)"$/ ) {
			# if no player number, skip
			$GameId=$1; my $name=$2; my $pnum=$3; my $pardname=$4; my $pardnum=$5; my $flt=$6;
			my ($lastname, $pardlastname) ;
			# print "GameId:$GameId pname1:$name pnum1:$pnum pname2:$pardname pnum2:$pardnum\n";
			if ( $name =~ /.*?\s+([\w\-\\.]+?)$/ ) {
				$lastname = $1 ;
			} else {print "match failed for lastname match for $name\n"}
			if ( $pardname =~ /.*?\s+([\w\-\\.]+?)$/ ) {
				$pardlastname = $1 ;
			} else {print "match failed for lastname match for $pardname\n"}
			(my $section) = $GameId =~ /.*?(\w)$/;
			$sections{$section} = 0; #create a list of sections to traverse later
			$orderednames{$lastname}{$name}{'pnum'}    = $pnum ; # hash of full names with this lastname with this pnum
			$orderednames{$lastname}{$name}{'section'} = $section ; # in this section
			$orderednames{$lastname}{$name}{'count'}++ ; # count how many times this person played in this event
			$orderednames{$pardlastname}{$pardname}{'pnum'}    = $pardnum ; # hash of full names with this lastname with this pnum
			$orderednames{$pardlastname}{$pardname}{'section'} = $section ; # in this section
			$orderednames{$pardlastname}{$pardname}{'count'}++ ; # count how many times pard played in this event

			$eventplayer{$pnum}{'section'}  = $section;
			$eventplayer{$pnum}{'name'}     = $name;
			$eventplayer{$pardnum}{'section'}  = $section;
			$eventplayer{$pardnum}{'name'}     = $pardname;
			if ( defined $eventplayer{$pnum}{$pardnum} ) {
				$eventplayer{$pnum}{$pardnum}{'pardname'} = $pardname ;
				$eventplayer{$pnum}{$pardnum}{'flt'}      = $flt;
				$eventplayer{$pnum}{$pardnum}{'count'}++; # if already exists
			} else { # if first time finding this pard
				$eventplayer{$pnum}{$pardnum}{'pardname'} = $pardname ;
				$eventplayer{$pnum}{$pardnum}{'flt'}      = $flt;
				$eventplayer{$pnum}{$pardnum}{'count'}    = 1;
			}
			if ( defined $eventplayer{$pardnum}{$pnum} ) {
				$eventplayer{$pardnum}{$pnum}{'flt'}      = $flt;
				$eventplayer{$pardnum}{$pnum}{'count'}++; # if already exists
			} else { # if first time finding this pard
				$eventplayer{$pardnum}{$pnum}{'pardname'} = $name ;
				$eventplayer{$pardnum}{$pnum}{'flt'}      = $flt;
				$eventplayer{$pardnum}{$pnum}{'count'}    = 1;
			}
		}
	}
}

	my $typicalGameId = "180123A";
	# show the list of the players in alphabetical order, from pnums ordered by lastname
	foreach my $sctn (sort alpha keys %sections) {
		my $gameid = $typicalGameId . $sctn;
		my $s=$event{$gameid}{$sctn}[0] ;
		my $m=$event{$gameid}{$sctn}[1] ;
		(my $maxmp) = $m =~ /(.*?)\/.*?\/.*/ ;
		$maxmp = 1000000 if $maxmp eq 'None';
		print "\n\nPlayers in 4th Tue events section: $sctn\n";
	 	print "\ttypical STRATS: $s typical MPLIMITS: $m\n";
		foreach my $ln (sort alpha keys %orderednames) {
			foreach my $fullname (sort alpha keys %{$orderednames{$ln}}) {
				my $mypnum = $orderednames{$ln}{$fullname}{'pnum'} ; # tmp var to reduce typing
				my $mymps = $mps{$mypnum} ;
				if ($eventplayer{$mypnum}{'section'} eq $sctn ) { # do if player in this section
					next if $orderednames{$ln}{$fullname}{'count'} < 2 ; # don't litter the list with onesies
					# print "player $fullname, ($orderednames{$ln}{$fullname}{'pnum'}) count=$orderednames{$ln}{$fullname}{'count'} \n";
					print "\n$fullname, ($mymps) $orderednames{$ln}{$fullname}{'count'} times";
					my $pardcnt = 0;
					foreach my $pardnum (keys %{$eventplayer{$mypnum}} ) { # for each partner this player partners with...
						next if $pardnum eq "section" or $pardnum eq "name" or $pardnum eq "flt";
						my $pardmps = $mps{$pardnum} ;
						# print " partner: $eventplayer{$mypnum}{$pardnum}{'pardname'} count:$eventplayer{$mypnum}{$pardnum}{'count'}\n";
						next if  $eventplayer{$mypnum}{$pardnum}{'count'} <= 1; # don't litter display with onesies
						if ($mymps + $pardmps < $maxmp) {
							print "\t" if $pardcnt == 0;
							print "\t\t\t\t" if $pardcnt > 0;
							print "+ $eventplayer{$mypnum}{$pardnum}{'pardname'}, ($pardmps) ";
							print "$eventplayer{$mypnum}{$pardnum}{'count'} times, ";
							print "flt $eventplayer{$mypnum}{$pardnum}{'flt'} (",$pardmps+$mymps,") total mps\n" ;
							$pardcnt++;
						}
					}
				}
			}
		}
	}

# make a list of player last names to sort on for display
sub alpha {$a cmp $b};

#!/usr/bin/perl -w
#
# Read a JSON<-xml file from ACBL Live-for-clubs USEBIO to generate an 'rg.pl'
# type txt results, then feed to ACBLmerge subs to create an HTML summary in
# ACBLmerge format style.

use strict;
use FindBin;
use lib $FindBin::Bin;

use Config;
use JSON::PP qw(decode_json) ;
use ACBLgamedecode;
use Time::Local;

# Exit codes
my $EXIT_SUCCESS           =    0;
my $EXIT_FILE_DNE_OR_ZEROLEN_ERR = -1;
my $EXIT_FILE_ERR          =   -2;
my $EXIT_OUTFILE_ERR       =   -3;
my $EXIT_EVENT_NOT_KNOWN   =   -4;
my $EXIT_ERR_NOT_GAME_FILE = -257;
my $EXIT_ARG_PARSING          =  -1;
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

my $VERSTR = '1.0';
# version history
# 1.0 initial release
#
my ($jf, $ofname) ;
$jf = $ARGV[0]  ;

$ofname = '' ;
if ( not -s $jf ) {
	warn "Invalid JSON file: $jf does not exist or is zero length";
	exit ($EXIT_FILE_DNE_OR_ZEROLEN_ERR);
}

	open (JSON, $jf) or die "\"$jf\": $!\n\n";
	my $biggulp = <JSON> ; # N.B. this reads only 1 line from the JSON file, but since there're 
	                       # no crlf's, it gets everything
	$biggulp =~ s/—//g ; 	# decode_json has a problem with some sort of UTF8 'dash' inserted to 
												# indicate a void by BridgeComposer
	$biggulp =~ s/null/\"\"/g ; # decode_json has a problem with "null" arguments-replace with ""
															# rather than nothing
	#$biggulp =~ s/\n/""/g ; # remove CR & LF if you edited the json file - NOPE
	my $hashref = decode_json($biggulp) ; # top level anonymous hash ref
	
	my %json   = %{$hashref} ;


print "keys:",join ',',keys %json,"\n";

# print "club = $gm->{'USEBIO'}{'CLUB'}{'CLUB_NAME'}, clubnum =$gm->{'USEBIO'}{'CLUB'}{'CLUB_ID_NUMBER'} \n";

exit ;

         
####################################################################################################################
######################################               Subroutines              ######################################  
####################################################################################################################

sub getcontent {
my	($url, $ua) = @_ ;
	# if ($opt_d) {print "\tGETting url = $url\n";}
my	$req = HTTP::Request->new(GET => $url);
	$req->referer("http://acbridge.org");
my	$response = $ua->request($req);
	if ($response->is_error()) {
		$| = 1; # to flush the next line
		printf " %s\n", $response->status_line;
		return ; # empty-handed
	} else {
my		$content = $response->content();
		# $bytes = length $content;
		# $count = ($content =~ tr/\n/\n/);
		# printf "%s (%d lines, %d bytes)\n", $response->title(), $count, $bytes;
		return $content ;
	}
}

sub findGame {
my	($escdatestrToFind, $clubcontent) = @_ ;
my @returnList = () ;
my	@arrayOfLines = split "\n", $clubcontent ;
	return if ! $escdatestrToFind or ! $clubcontent ;
	while (@arrayOfLines) {
my	$line = shift @arrayOfLines ;
		if ($line =~ /$escdatestrToFind/) {
			# ($untaggedline = $line) =~ s/<[^>]*>//gs ;
			# $untaggedline  =~ s/  //g ; # remove extra spaces
			# push @returnList, $untaggedline ; # date
			# print "$untaggedline\n"; # date

			$line = shift @arrayOfLines ; # event info
			(my $untaggedline = $line) =~ s/<[^>]*>//gs ;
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
	my ($clubdir, $gameid, $date, $BBOGameNo, $MAE, $hour) ;

	# after 12/2022, I save the html files by CTRL-S from the browser; this method does NOT preserve the filename,
	# 230102.BBO2023-01-02_VACB277004_67422_20A.E.html as they are stored in the TCG archive;
	# instead the browser saves the file according to the HTML tag <title>...</title>, which has a different format:
	# Ex: 2023-01-02 #67419 Mid-Valley Open Mon 6 30.html  grump, grump

	if ($htmlf =~ /BBO/) { # from 5/2020 thru 12/2022
	  ($clubdir, $gameid, $date, $BBOGameNo, $MAE) = $htmlf =~
			/(\w+_results)\\\d+\\\d+\\(\d{6})\.BBO([\d-]+)_VACB\d{6}_(\d+)_.*?\.(\w)\.html/;
	} elsif ($htmlf =~ /Mid-Valley/ ) {
	  ($clubdir, $date, $BBOGameNo, $hour) = $htmlf =~ 
			/(\w+_results)\\\d+\\\d+\\([\d-]+) #(\d+) Mid-Valley.*?(\d+) \d+\.htm/; # second week of 1/23 was .html
		$MAE = $hour == 1 ? 'A' : $hour == 6 ? 'E' : '?';
		($gameid = $date) =~ s/[\s-]//g ; # remove space & '-'
		$gameid =~ s/^20//; #trim '20' from '2023'
	} else { # not a TCG game
		warn "Not a TCG game, but we'll try anyway.\n";
	  ($clubdir, $gameid, $MAE) = $htmlf =~ /(\w+_results)\\(\d{6})(\w)/;
	}
	# warn "Parsing $htmlf:\n clubdir $clubdir date $date BBOGameNum $BBOGameNo gameid $gameid$MAE\n";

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

	my  (%lastPlace,  @pidlist) ; # array of arrays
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
	foreach my $strat (@stratlist) {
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
# Online bonus: from 05/2020 thru 06/30/2021, online games masterpoint awards were 150% of club award.  Beginning 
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
#   	@sortedAllRanked = [B2, B6, B12, B8, B13, B5, B11, B15, ... ] ; e.g. pids sorted by Pct (non-award winners in it)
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
# Traverse pid list sorted by Pct.  Identify their finish in each strat from allRanked.  Assign the award due to that finish in $Pts{$pid}{$strat}.
# Comprehend ties by combining shared awards.  
# Disallow 'NE' pairs from award, but assign Rank if within depth of award.
#
#  Final step: 
#    assign largest $Pts{$pid} to $Awd{$pid}; assign associated strat to $Rsn{$pid}; assign associated rank to $Rank{$pid}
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
	# $Pts{pid}{strat} is temporary store of all possible point awards for all strats for this pid.
	# Sorting %allranked is impossible due to potential ties, so traverse @sortedpids which includes
	# all pids, whether ranked or not.  If not ranked, move on. 

	my ($lowest_tie_place, $highest_tie_place, $finish, $pid, @tiedpids, $flt, $tie_depth ) ;
  my $combinedAward = 0 ; 

	# Loop thru the pidlist, and assign each award to %Pts{$pid}{$strat} for each rank in each eligible strat for each pid who finished in that strat in
	# that place.  Watch for NE pairs.

	my $NEFinish = '' ; # save the finish of a NE pair: $NEFinish = $finish; pairs who finish behind this pair receive the previous pid's award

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
			# For strat A finish only, if an NE pair finished above them, then the NE pair's award goes to this
			# pair, and each following strat A finisher also gets the next higher award.  So if $NEFinish exists, 
			# assign the award for the next-higher finish ($finish-1) to this pair.  
			# But first check for ties.  If the NE pair tied, edit results by hand.  It's too messy to deal with.
			# Check for ties across strats; lower strat pair doesn't combine with higher strat, but instead shares with 
			# lower strat pair, if any.  Sheesh.
			if ($finish =~ /(\d+)\/(\d+)/ ) {
				my $lowest_tied_finish = $1;
				my $highest_tied_finish = $2;
				my $tie_depth = $highest_tied_finish - $lowest_tied_finish ;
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
			# last if ((scalar @{$Places{'A'}} == 0 ) and (scalar @{$Places{'B'}} == 0 ) and (scalar @{$Places{'C'}} == 0 ));
		} # end of loop of strats
		# print "\n";
	} # end loop of sorted pairs

	# Compare all possible flighted awards and assign the biggest one.

	# Loop thru all pids and all strats again to find the largest award if multiple %Pts{$pid}{$strat} entries found for $pid in $strat
	#   e.g. could find 5th(A), 3rd(B), 1st(C) for a C pair.  Assign largest award.
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid}{'Flt'} ; # exclude 'NE' pairs since they have no award
		next if $flt eq 'NE' ;
		foreach my $strat (@stratlist) {
			next if ($flt lt $strat ) ; # prevent poaching of lower award by higher strat pids - unnecessary since rankPairs ensures this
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
	# Loop through all pids.  Look for ties.  Deplete $Places{$strat} for all strats for which this pid is eligible. 
	# If no Places{$strat} are available for this pid, then delete %Awd{$pid} & %Rsn{$pid} & %finish{$pid}{$strat}
	# If tied for last available Place, the award is the sum of last place added to next necessary Place(s).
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
			if ( @{$Places{$strat}} and ($flt ge $strat ) ) { # Any Places left in depth of strat $strat for this pid without poaching?
				$winner++;
				# check for ties before depleting Places.  
				# If tied, 
				#  1) deplete Places for each tied pid.  
				#  2) shift @sortedAllRanked list for each tied pid except the original pid
				$finish = $allRanked{$pid}{$strat} ; # finish is "Rank" within strat $strat
				if ($finish =~ /(\d+)\/(\d+)/ ) { # is tied
					my $lowest_tied_finish = $1;
					my $highest_tied_finish = $2;
					my $tie_depth = $highest_tied_finish - $lowest_tied_finish ;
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
		# all Places{$strat} empty ?  Then yer done. The remaining pids are, um, not winners.  They are beyond the depth of 
		# despair, er, award.
	}
	# if ((scalar @{$Places{'A'}} == 0 ) and (scalar @{$Places{'B'}} == 0 ) and (scalar @{$Places{'C'}} == 0 )) {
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
		# print ACBLRESULTS $fline, "\n";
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
    my $bnum = $bnums[$ix];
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


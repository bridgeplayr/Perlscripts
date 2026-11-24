#!/usr/bin/perl -w
#

my @stratlist = ('A','B','C');
my %pairs;
$pairs { 'A1'}{'Score'} = 73.5;
$pairs { 'A1'}{'Flt'} = 'C';
$pairs { 'A2'}{'Score'} = 83; 
$pairs { 'A2'}{'Flt'} = 'B';
$pairs { 'A3'}{'Score'} = 87;
$pairs { 'A3'}{'Flt'} = 'A';
$pairs { 'A4'}{'Score'} = 78.5;
$pairs { 'A4'}{'Flt'} = 'A';
$pairs { 'A5'}{'Score'} = 74;
$pairs { 'A5'}{'Flt'} = 'B';
$pairs { 'A6'}{'Score'} = 74.5;
$pairs { 'A6'}{'Flt'} = 'C';
$pairs { 'A7'}{'Score'} = 58.5;
$pairs { 'A7'}{'Flt'} = 'C';
$pairs { 'A8'}{'Score'} = 70.5;
$pairs { 'A8'}{'Flt'} = 'B';
$pairs { 'A9'}{'Score'} = 83.5;
$pairs { 'A9'}{'Flt'} = 'C';
$pairs {'A10'}{'Score'} = 65;
$pairs {'A10'}{'Flt'} = 'B';
$pairs {'A11'}{'Score'} = 50.5;
$pairs {'A11'}{'Flt'} = 'C';
$pairs {'A12'}{'Score'} = 111;
$pairs {'A12'}{'Flt'} = 'A';
$pairs {'A13'}{'Score'} = 65;
$pairs {'A13'}{'Flt'} = 'A';
$pairs {'A14'}{'Score'} = 96.5;
$pairs {'A14'}{'Flt'} = 'A';
$pairs {'A15'}{'Score'} = 72.5;
$pairs {'A15'}{'Flt'} = 'C';
$pairs {'A16'}{'Score'} = 88.5;
$pairs {'A16'}{'Flt'} = 'B';

my (%prcnt, %pids, %sortedpids ) ;
my (%depth, %Places);
foreach my $pid (keys %pairs) {
	$flt = $pairs{$pid}{'Flt'} ;
	$prcnt{'A'}++ ;
	$prcnt{'B'}++ if ($flt eq 'B') or ($flt eq 'C') ;
	$prcnt{'C'}++ if ($flt eq 'C') ;
	push (@{$pids{$flt}}, $pid) ; # pids is a hash of arrays
}

foreach my $flt (@stratlist) { 
	$depth{$flt} = sprintf("%2.0f", 0.4 * $prcnt{$flt} );
	if   ($prcnt{'C'} == 3 )                      { $depth{'C'} = 2; } # an apparent exception to 40% rule
	for my $finish (1..$depth{$flt}) {
		push (@{$Places{$flt}}, $finish); # create a list @Places{'A'}=[1,2,3,4,5] e.g.
	}
}

print "\n\tDepth of Award\n";
print " A\t B\t C\n";
print "$depth{'A'}\t$depth{'B'}\t$depth{'C'}\t\n";

my %nPlayers;
my $gmidB = 'B' ;
$nPlayers{'B'} = 0 ;
$prcnt{'A'} = $prcnt{'A'} + $nPlayers{$gmidB} ;

my @mplimits = ('None', 1500, 500);
# within each strat, sort list of pair_ids by score
foreach my $flt (@stratlist) {
	@{$sortedpids{$flt}} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pids{$flt}} ); # sort descending
}

my $psortedpids = \%sortedpids;
my $pstratlist = \@stratlist;
my $ppairs = \%pairs ;
my %allRanked = rankPairs ($pstratlist, $psortedpids, $ppairs) ;

my $pprcnt = \%prcnt ;
my $pmplimits = \@mplimits;

my $specialFactor = 1.5 ;
my %myAwards = calcAwards($specialFactor, $pprcnt, $pstratlist, $pmplimits) ; # %myAwards{'A'}{1} = 1.4 e.g.

print "\n\n# Place pid \tscr \tFlt \tRnk1 \tRnk2 \tRnk3\tAwdA\tAwdB\tAwdC\n" ;
# all pids are in %allRanked
my @sortedAllRanked = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } keys %allRanked ;

my (%finish, %Pts, $reason);
my $place = 0;
my $combinedAward = 0;
foreach my $pid (@sortedAllRanked) {
 	$place++ ;
 	my $score   = $pairs{$pid}{'Score'};
 	my $flt     = $pairs{$pid}{'Flt'} ;
	print "#  $place   $pid \t$score \t$flt ";
 	foreach my $f (@stratlist) {
		$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '     ' ;
		# if tied, combine award for all tied finishes
		# any ties for this strat for this finish?
		if ($finish{$f} =~ /(\d+)\/(\d+)/ ) {
			$lowest_tied_finish = $1;
			$highest_tied_finish = $2;
			$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
			for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
				$combinedAward += $myAwards{$f}{$lowest_tied_finish+$indx} ;
			}
			$Pts{$pid}{$f} = sprintf("%4.2f", $combinedAward / ($tie_depth + 1 ) ) ;
			$combinedAward = 0 ; # reinitialize
		} elsif ($f le $flt ) {
			$Pts{$pid}{$f} = $myAwards{$f}{$finish{$f}} ;
		} else {
			$Pts{$pid}{$f} = '' ;
		}
	}
	print "\t$finish{'A'} \t$finish{'B'} \t$finish{'C'}\t$Pts{$pid}{'A'}\t$Pts{$pid}{'B'}\t$Pts{$pid}{'C'}\n";
}

# print "\n\n# Flt finish   Award * $specialFactor SpecialFactor\n" ;
foreach my $f (@stratlist) {
	for (my $indx=1; $indx<=$prcnt{$f}; $indx++) {
		my $award = $myAwards{$f}{$indx} ;
		# print "#  $f   $indx       $award\n";
	}
}
my ( %Rank, %Awd, %Rsn );
my $pallRanked = \%allRanked ;
my $pmyAwards  = \%myAwards  ;
my $pPlaces  = \%Places  ;

($pPts, $pRank, $pAwd, $pRsn) = rankAwardReason ($pallRanked, $psortedpids, $ppairs, $pstratlist, $pPlaces, $pmyAwards ) ;
%Pts  = %{$pPts} ;
%Rank = %{$pRank} ;
%Awd  = %{$pAwd} ;
%Rsn  = %{$pRsn} ;

print "\n\t\tWinners list\n";
print "\n\n# Place pid \tscr \tFlt \tRnk1 \tRnk2 \tRnk3\tAwdA\tAwdB\tAwdC\tAward(Rsn)\n" ;
$place = 0 ;
foreach my $pid (@sortedAllRanked) {
 	$place++ ;
 	my $score   = $pairs{$pid}{'Score'};
 	my $flt     = $pairs{$pid}{'Flt'} ;
 	print "#  $place   $pid \t$score \t$flt ";
 	foreach my $f (@stratlist) {
		$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '     ' ;
		$Pts{$pid}{$f} = defined $Pts{$pid}{$f} ? $Pts{$pid}{$f} : '      ' ;
	}
	$Awd{$pid} = defined $Awd{$pid} ? $Awd{$pid} : '';
	$Rsn{$pid} = defined $Rsn{$pid} ? "\($Rsn{$pid}\)" : '';
  print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}\t$Pts{$pid}{'A'}\t$Pts{$pid}{'B'}\t$Pts{$pid}{'C'}\t$Awd{$pid}$Rsn{$pid}\n";
}


print "\n\n\t\tRecap\n";
print "\nNo Name                   Name        |Flt|\tRnk-A|Rnk-B|Rnk-C| Score | Pct | Awards \n";
foreach my $pid (sort bypid @sortedAllRanked) {
	my $pidcopy = $pid;
	(my $pd = $pidcopy) =~ s/^\w// ;
	my $plyr1   = "First Player" ; #$pairs{$pid}{'player1'};
	my $plyr2   = "Second Player" ; #$pairs{$pid}{'player2'};
 	my $flt     = $pairs{$pid}{'Flt'} ;
 	my $score   = $pairs{$pid}{'Score'};
 	my $Pct     = sprintf("%4.2f", 100*$pairs{$pid}{'Score'}/154 );
 	print " $pd $plyr1   $plyr2 \t$flt ";
 	foreach my $f (@stratlist) {
		$finish{$f} = defined $allRanked{$pid}{$f} ? $allRanked{$pid}{$f} : '. ' ;
	}
	$Awd{$pid} = defined $Awd{$pid} ? $Awd{$pid} : '';
	$Rsn{$pid} = $Rsn{$pid} =~/\w/ ? "\($Rsn{$pid}\)" : '';
  print "\t$finish{'A'}\t$finish{'B'}\t$finish{'C'}| $score   $Pct   $Awd{$pid}$Rsn{$pid}\n";
}

# $specialFactor = 1 ;
# $pprcnt = \%prcnt ;
# $pmplimits = \@mplimits;
# %myAwards = calcAwards($specialFactor, $pprcnt, $pstratlist, $pmplimits) ; # %myAwards{'A'}{1} = 1.4 e.g.

# print "\n\n# Flt finish   Award * $specialFactor SpecialFactor\n" ;
# foreach my $f (@stratlist) {
# for (my $indx=1; $indx<=$prcnt{$f}; $indx++) {
# 		my $award = $myAwards{$f}{$indx} ;
# 		print "#  $f   $indx       $award\n";
# 	}
# }

sub rankPairs {
	# in each strat, rank all players, comprehend ties
	my ($pstratlist, $psortedpids, $ppairs) = @_ ;
	my @stratlist = @{$pstratlist} ;
	my %sortedpids = %{$psortedpids} ;
	my %pairs = %{$ppairs} ;

	my ($lowest_tie_place, $rankString, %allRank, $pid, @tiedpids, $flt, $Score ) ;
	my $tie_depth = 0 ;

	my   @pidlist ; # array of arrays
	push @{$pidlist[0]}, @{$sortedpids{'A'}}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # all pids
	push @{$pidlist[1]}, @{$sortedpids{'B'}}, @{$sortedpids{'C'}} ; # strat B & C pids
	push @{$pidlist[2]}, @{$sortedpids{'C'}} ; # only C pids
	@{$pidlist[0]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[0]} ); # sort descending
	@{$pidlist[1]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[1]} );
	@{$pidlist[2]} = sort { $pairs{$b}{'Score'} <=> $pairs{$a}{'Score'} } (@{$pidlist[2]} );

	for (my $indx=0; $indx<scalar @pidlist; $indx++) {
		my $f = $stratlist[$indx] ;
		# print "\nRanking strat $f\n";
		for (my $place=1; $place<=scalar @{$pidlist[$indx]}; $place++) {
			my $oFi = $place - 1 ; # first place in @{$sortedpids[$indx]} is index 0 
			$pid = $pidlist[$indx][$oFi] ;
			$flt = $pairs{$pid}{'Flt'} ;
			$Score = $pairs{$pid}{'Score'} ;
			# print "place $place pid=$pid, Flt=$flt Score=$Score ";

			# look for ties unless this is the last place pid
			if ($place < scalar @{$pidlist[$indx]} ) { # not last place pid?
				# save 'place', then look ahead to next pids score.
				$lowest_tie_place = $place ; # current stratFinish up for grabs 
				# does the next pair ($oFi+1) have the same score? (tied?) & are they eligible?
				while (  $pairs{$pidlist[$indx][$oFi]}{'Score'} == 
								 $pairs{$pidlist[$indx][$oFi+1]}{'Score'} ) {

					# get next pair's flt - are they eligible for award from this strat f?
					my $nextPairspid = $pidlist[$indx][$oFi+1] ;
					my $nextPairsFlt = $pairs{$nextPairspid}{'Flt'} ;
					push (@tiedpids, $nextPairspid) ; # add first $pid later
					$tie_depth++ ; # count number of other eligible pids tied for this stratFinish
					$place++ ;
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
				# assign rankstring to this pair for strat f
				$rankString = "$place" ; # e.g. "3"
				# print " finish=$rankString\n";
				$allRank{$pid}{$f} = $rankString ;
			}
		} # end of loop for this pid in ($place)th place in flight $f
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
		print "\nScoring strat $f\n";
		for (my $place=1; $place<=scalar @{$pidlist[$indx]}; $place++) { # place within strat f
			my $oFi = $place - 1 ; # first place in @{$sortedpids[$indx]} is index 0 
			$pid = $pidlist[$indx][$oFi] ;
			$flt = $pairs{$pid}{'Flt'} ;
			print "$pid $flt player";

			$finish = $allRanked{$pid}{$f} ; # finish is "Rank" within strat f
			print " ranked $finish";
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
			print ", eligible for $Pts{$pid}{$f} pts\n";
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
	# If no Places{$f} are available for this pid, then delete %Awd{$pid} & %Rsn{$pid}
	# If tied for last, all share the award.
	PID:
	print "\n\n";
	foreach my $pid (@sortedAllRanked) {
		my $flt = $pairs{$pid}{'Flt'} ; ;
		FLT:
		foreach my $f (@stratlist) {
			next if $flt lt $f ;
			print "Examining $pid $flt finish=$allRanked{$pid}{$f}\($f\)\n";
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
			print "Removing award from $pid\n";
			delete $Awd{$pid} ; # beyond the depth of award for all flts
			delete $Rsn{$pid} ;
		} else { # you get to keep your award
			print "Allowing award for $pid\n";
			$winner = 0; # reset 
		}
		# last test:
		# all Places{$f} empty ?  Then yer done. The remaining pids are, um, not winners.  They are beyond the depth of 
		# despair, er, award.
		if ((scalar @{$Places{'A'}} == 0 ) and (scalar @{$Places{'B'}} == 0 ) and (scalar @{$Places{'C'}} == 0 )) {
			print "No further winners \n";
		}
	}

  $pPts = \%Pts; $pRank = \%Rank; $pAwd = \%Awd; $pRsn = \%Rsn ;

	return ($pPts, $pRank, $pAwd, $pRsn) ;
}

sub bypid {
	# assume pid is like A12 without trailing NS or N or EW or E
	my ($pida, $pidb );

	($pida = $a) =~ s/^\w// ;
	($pidb = $b) =~ s/^\w// ;

	$pida <=> $pidb ; # sort ascending

}


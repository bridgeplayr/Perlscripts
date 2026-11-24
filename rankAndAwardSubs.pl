# If tied, share rank 
# Tied ranking is messy.  Take this extreme example 
# Place pid scr   Flt  Rnk1S  Rnk2S  Rnk3S
#  1     10 40     B    1      1
#  2      9 39     A   2/3
#  3      8 39     C   2/3     2      1
#  4      7 30     A   4/6       
#  5      6 30     B   4/6    3/4
#  6      5 30     C   4/6    3/4     2
#  7      4 20     B   7/9    5/7          award only if B depth > 5 , A depth > 7
#  8      3 20     C   7/9    5/7    3/4
#  9      2 20     C   7/9    5/7    3/4
# 10      1 19     C  10/11    8      5
# 11     11 19     A  10/11    
#  Rank1 - all 11 pids are eligible to be ranked in top strat
#   pids 9 & 8 are tied for 2nd-3rd in strat A
#   pids 7,6,5 are tied for 4th-6th place.  
#   pids 4,3,2 are tied for 7th-9th place.
#   pids 1,11 are tied for 10th-11th place.
#  Rank2 - smaller population (8=3+5) - only flt B & C are eligible 
#   pid 10 is 1st
#   pid  8 is 2nd
#   pids 5,6 are tied for 3rd-4th
#   pids 2,3,4 are tied for 5th-7th place.
#   pid 1 is 8th (solely)
#  Rank3 - smaller population (5) - only flt C eligible
#   pid 8 is 1st (solely, since pid 2 doesn't qualify for Rank3)
#   pid 5 is 2nd (   "          pid 4,6 don't    "             )
#   pids 2,3 are tied for 3rd-4th
#   pid 1 is 5th (solely)

sub rankPairs {
# in each strat, rank players
my (@stratlist, @sortedpids, %pairs) = @_ ;

my ($orderOfFinishIndx, $lowest_tie_place, $rankString, %allRank, $pid, @tiedpids, $flt) ;
$tie_depth = 0 ;

	foreach my $f (@stratlist) {
		for (my $place=1; $place<=scalar @sortedpids; $place++) {
			$orderOfFinishIndx = $place - 1 ; # first place is index 0 in @sortedpids array
			$pid = $sortedpids[$orderOfFinishIndx] ;
			$flt = $pairs{$pid}{'Flt'} ;
			next if $flt < $f ; # eliminate non-eligible pids 

			# save this 'place', then look ahead to next (eligible) score.
			$lowest_tie_place = $place ; # current place up for grabs 
			# does the next sortedpid pair ($orderOfFinishIndx+1) have the same score? (tied?) & are they eligible?
			while (  $pairs{$sortedpids[$orderOfFinishIndx]}{'Score'} == 
				       $pairs{$sortedpids[$orderOfFinishIndx+1]}{'Score'} ) {

			  $flt = $pairs{$sortedpids[$orderOfFinishIndx+1]}{'Flt'} ;
			  next if $flt < $f ; # eliminate non-eligible pids 
			  $pid = $sortedpids[$orderOfFinishIndx+1] ;
				push (@tiedpids, $pid) ;
				$tie_depth++ ; # count number of other pids tied for this place
				$place++ ; # advance to next place until no more tied scores
			}
			if ($tie_depth) { # any ties? 
				# assign same rankstring to all tied pairs
				foreach my $prid (@tiedpids) {
				  $rankString = "$lowest_tie_place" . '/' . "$lowest_tie_place + $tie_depth" ; # e.g. "2/3"
		      $allRank{$prid}{$f} = $rankString ;
				}
				$tie_depth = 0 ; # reset for next place tie search
				@tiedpids = () ; # reset the list of tied pids
			} else {
				# assign rankstring to this pair
				$rankString = "$place" ; # e.g. "3"
		    $allRank{$pid}{$f} = $rankString ;
			}
		}
		$allRank{$pid}{$f} = $rankString ;
	}
	return %allRank ;
}

sub rankAwardReason {
# assign section ranking, award, and reason for each pair
# flt A plyrs eligible only for %myAwards{'A'}{$place{'A'}} to $depth{'A'} of A awards
# flt B plyrs eligible for %myAwards{'A'}{$place{'A'}} & %myAwards{'B'}{$place{'B'}} to the depth of A & B awards
# flt C plyrs eligible for %myAwards{'A'}{$place{'A'}} & %myAwards{'B'}{$place{'B'}} & %myAwards{'C'}{$place{'C'}}

	my (%allRanked, @sortedpids, %pairs, @stratlist, %Places, %myAwards) = @_ ;

	my (%Rank, %Awd, %Rsn ) ;
  my $combinedAward = 0 ; 
	my %Pts ;
	# $Pts{pid}{flt} is temporary store of all possible point awards for all flts for this pid.
	# pid will get the largest award

	my ($lowest_tie_place, $highest_tie_place, $tie_depth ) ;

	# loop thru the sortedpid list, and assign all possible awards from each eligible strat to each pid, 
	# but only down to the depth allowed.  Compare all possible flighted awards and assign the biggest one.
	for (my $place=1; $place<=scalar @sortedpids; $place++) {
		foreach my $f (@stratlist) {
			my $pid = $sortedpids[$place-1] ;
			my $flt = $pairs{$pid}{'Flt'} ;

			my $finish = $allRanked{$pid}{$f} ; 
			# any ties for this strat for this finish?
			if ($finish ~= /(\d+)\/(\d+)/ ) {
				$lowest_tied_finish = $1;
				$highest_tied_finish = $2;
				$tie_depth = $highest_tied_finish - $lowest_tied_finish ;
				for (my $indx=0; $indx<=$tie_depth; $indx++ ) {
					$combinedAward = $myAwards{$f}{$lowest_tied_finish+$indx} ;
				}
        $Pts{$pid}{$f} = $combinedAward / ($tie_depth + 1 );
			} else { # not a tied finish
        $Pts{$pid}{$f} = $myAwards{$f}{$place} ;
			}

			# find the largest award if multiple myAwards{$flt} found for $allRank{%f}in %Pts{$pid}{$flt} 
			#   e.g. could find 5th(A), 3rd(B), 1st(C) for a C pair.  Assign largest award.
			if (scalar keys %$Pts{$pid} > 1 ) {
				my @fltlist = sort $Pts{$pid}{$b} <=> $Pts{$pid}{$a} (keys %$Pts{$pid} ); # sort descending
				$Awd{$pid}  = $Pts{$pid}{$fltlist[0]};
				$Rsn{$pid}  = $fltlist[0] ;
			} else {
				$Awd{$pid} = $Pts{$pid}{$flt} ;
				$Rsn{$pid} = $Pts{$pid} ;
			}
		} # end of stratloop for this $pid
			# end the loop when you've given out all the myawards
			last if ((scalar @$Places{'A'} == 0 ) and (scalar @$Places{'B'} == 0 ) and (scalar @$Places{'C'} == 0 ));
	} # end loop of sorted players

	return (%Rank, %Awd, %Rsn) ;
}

Depth of Award normal club Games (40% Total)
tables	places
	3-6			2
	7-8		  3
	9-11		4
 12-13		5
 14-16		6


Depth of Award Special Games
tables	places
	3				2
	4				3
	5-6			4
	7-9			5
	10+			6
	...	additional awards if calc'd award is >=1.0
	up to a maximum of 25% of total number of pairs
	in the field

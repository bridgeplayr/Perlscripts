#!/usr/bin/perl -w

# my $csvhome  =
# "H:\\Documents\\bridge\\BridgeDB\\csv\\new";

open (LOG, ">H:\\Documents\\bridge\\BridgeDB\\Perlscripts\\checkPLINFO.log")
				or die "checkPLINFO.log: $!\n";

# LAST_NAME,FIRST_NAME,PLAYER_NO,STREET1,STREET2,CITY,STATE,TOT_POINTS,[id]
open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFOaddnums.csv") or 
		die "PLINFOaddnums.csv: $!\n";

my @player;
my $indx=0;
while (<PL>) {
	($l,$f,$num,$str1,$str2,$city,$st,$mps,undef) = split ',' ; 
	$player[$indx] = [$l,$f,$num,$str1,$str2,$city,$st,$mps]; # anonymous array
	$indx++;
}

my @sortedbynum = sort alpha @player ; # some playernums have "#"
my $lastpnum='';
foreach my $playerRef (@sortedbynum) {
	if ($playerRef->[2] eq $lastpnum) {
		print "Bad news: lastpnum $lastpnum = this pnum $playerRef->[2]\n";
		print LOG "Bad news: lastpnum $lastpnum = this pnum $playerRef->[2]\n";
	}
	$lastpnum = $playerRef->[2];
}

my @sortedbyname = sort bylastname @player ;
my $lastln='';
my $lastfn='';
$lastpnum='';
my $lastaddrmps='';
foreach my $plr (@sortedbyname) {
	if ($plr->[0] eq $lastln and 
			$plr->[1] eq $lastfn) {
  $addrmps = "$plr->[3] $plr->[4] $plr->[5] $plr->[6] $plr->[7]";
		print 
		"This player's info,  $plr->[1] $plr->[0] ($plr->[2]) $addrmps\n";
		print 
		"same as prev player, $lastfn $lastln ($lastpnum) $lastaddrmps\n";
		print LOG
		"This player's info,  $plr->[1] $plr->[0] ($plr->[2]) $addrmps\n";
		print LOG
		"same as prev player, $lastfn $lastln ($lastpnum) $lastaddrmps\n";
	}
	$lastln   = $plr->[0];
	$lastfn   = $plr->[1];
	$lastpnum = $plr->[2];
  $lastaddrmps = "$plr->[3] $plr->[4] $plr->[5] $plr->[6] $plr->[7]";
}


sub bylastname {

#	$lasta  = $a->[0] ;
#	$firsta = $a->[1] ;
#	$pnuma  = $a->[2] ;

#	$lastb  = $b->[0] ;
#	$firstb = $b->[1] ;
#	$pnumb  = $b->[2] ;

			# compare last name first
			# compare first name second
		$a->[0] cmp $b->[0]
		       	||
		$a->[1] cmp $b->[1]
						||
		$a->[2] cmp $b->[2]; #pnum tiebreaker
}


sub byId {
	# sort pair_id or team_id 
	# 1,2,3,4 or
	# A1N,A1E,A2N,A2E...A10N,A10E for a single section pairs game or 
	# A1N,A1E ... A9N,A9E B1N,B1E ... B10A,B10E for a 2-section pairs game
	#
	# Sort order: section letter, team/pair number, reverse direction (N before E)
	# Section sometimes missing; dir sometimes missing, but number never missing
	my ( $sctna,$sctnb, 
			 $numa, $numb,
		 	 $dira, $dirb  ) ;

	($sctna, $numa, $dira) = $a =~ /(\w*)(\d+)(\w*)/ ;
	($sctnb, $numb, $dirb) = $b =~ /(\w*)(\d+)(\w*)/ ;

	$sctna cmp $sctnb
					||
	$numa <=> $numb
					||
	$dirb cmp $dira ;
}
sub numerically { $a <=> $b };
sub alpha { # pnum comparison
	$a->[2] cmp $b->[2]
};

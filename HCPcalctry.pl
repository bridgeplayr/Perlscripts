#!/usr/bin/perl -w

# query to acquire the deals from a time period;  
# "select GameId, club, board_id, deal from handsdd where <Date range>;"
# query which seat PNUM played in for each bd of each game in that time period
# "select GameId, club, board_id, npnum, spnum, epnum, wpnum from results where <Date range>
# 	and ((npnum=7889224) or (spnum=7889224) or (epnum=7889224) or (wpnum=7889224));"

# Sum the HCP for each game for player with PNUM as determined by the seat PNUM occupied.

open (DL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\MySQL_queries\\23Deals.csv") 
	or die "23Deals.csv: $!\n";
open (SEAT, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\MySQL_queries\\23NSEWchair.csv") 
	or die "23NSEWchair.csv: $!\n";

my @SEAT = qw (W N E S) ;
my %HCP;
my ($GameId, $club, $bd, %cards ) ;
my $pnum = 7889224 ; # me


my $foo = <DL>; # gobble header line
while (<DL>) {
	chomp;

	($GameId, $club, $bd, $deal) = split ',', $_;
	
	$club =~ s/"//g ; # remove all unwanted "

	my @hands = split " ", $deal ;
	$hands[0] =~ s/W:// ; # clean up West hand

	$HCP{$GameId}{$club}{$bd}{'W'} = 0 ; # occasional Yarborough
	$HCP{$GameId}{$club}{$bd}{'N'} = 0 ; 
	$HCP{$GameId}{$club}{$bd}{'E'} = 0 ; 
	$HCP{$GameId}{$club}{$bd}{'S'} = 0 ; 

	foreach my $seatidx (0..3) {
		my $seat = $SEAT[$seatidx] ;
		foreach my $card (split //, $hands[$seatidx]) { # each seat has 16 'cards' including 3 '.' suit separators
			next if $card eq '.' ; # suit separator

			$HCP{$GameId}{$club}{$bd}{$seat} += 4 if $card eq 'A';
			$HCP{$GameId}{$club}{$bd}{$seat} += 3 if $card eq 'K';
			$HCP{$GameId}{$club}{$bd}{$seat} += 2 if $card eq 'Q';
			$HCP{$GameId}{$club}{$bd}{$seat} += 1 if $card eq 'J';
		}
		if ($bd == 5 ) {
			echo "game $GameId, club $club, bd=5 $seat hand.  HCP = $HCP{$GameId}{$club}{$bd}{$seat}\n" ;
		}
	}
}

$foo = <SEAT>; # gobble header line
while (<SEAT>) {
	chomp;

	($GameId, $club, $bd, $Npnum, $Spnum, $Epnum, $Wpnum) = split ',', $_;
	$club =~ s/"//g ; # remove all unwanted "

	$HCP{$GameId}{'total'} += $HCP{$GameId}{$club}{$bd}{'W'} if $pnum eq $Wpnum;
	$HCP{$GameId}{'total'} += $HCP{$GameId}{$club}{$bd}{'N'} if $pnum eq $Npnum;
	$HCP{$GameId}{'total'} += $HCP{$GameId}{$club}{$bd}{'E'} if $pnum eq $Epnum;
	$HCP{$GameId}{'total'} += $HCP{$GameId}{$club}{$bd}{'S'} if $pnum eq $Spnum;
	
	$HCP{$GameId}{'bdsPlayed'}++; 
}

foreach my $game (sort keys %HCP) {
	next if ! $HCP{$game}{'bdsPlayed'} ;
	# print "bds played game $game = $HCP{$game}{'bdsPlayed'} \n";
	$HCP{$game}{'ave'} = sprintf ("%4.2f",($HCP{$game}{'total'} / $HCP{$game}{'bdsPlayed'} )) ; 
	print "\tGame $game Ave HCP for $pnum for $HCP{$game}{'bdsPlayed'} bds = $HCP{$game}{'ave'}\n"; 
}
foreach my $game (sort keys %HCP) {
	next if ! $HCP{$game}{'bdsPlayed'} ;
	print "$game,$HCP{$game}{'ave'}\n"; 
}

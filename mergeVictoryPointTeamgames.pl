#!/usr/bin/perl -w
#
open (OUT, ">mergeVPgames.bat") or die "mergeVPgames.bat: $!\n";

open (VP, "<G:\\Documents\\bridge\\BridgeDB\\csv\\VPgames.txt") or die "VPgames.txt: $!\n";
open (MERGE,"<G:\\Documents\\bridge\\albanycorvallisbridgeclub.org\\game_scores\\finalmergeall.bat") or
				die "finalmerge.txt: $!\n";

my @VPgames = <VP> ; #read the whole file 
my @Merge   = <MERGE>;

foreach my $VPgame (@VPgames) {
	chomp $VPgame;
	my @game = split /,/, $VPgame;
	print "Looking for $game[0]\n";
	# find the line calling ACBLmerge for this game
	foreach my $mergecmd (@Merge) {
		chomp $mergecmd;
		if ($mergecmd =~ /$game[0]/) {
			print OUT "$mergecmd\n";
			print "found $mergecmd\n";
		}
	}
}

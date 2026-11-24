#!/usr/bin/perl -w
#
# Open the JSON files in
# albanycorvallisbridgeclub.org\game_scores\regression\...\*.json and
# get the fields required to build an eventDB consisting of 4 tables:
# Events, Players, HandsDDS, Results.  The JSON files include 3 top
# level hashes: event, players, & boards (hands). Unused top level
# hashes: 'creator', 'version'
#
# If starting from scratch, include the header line as the first line of
# the table - this identifies all of the fields in the table.  For later
# incremental additions to the existing table, you don't need to add the
# header.

use JSON::PP qw(decode_json) ;

my $home  =
"G:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\regression\\";

chdir $home or die "Can't cd to $home: $!\n";

open (LOG, ">G:\\Documents\\bridge\\BridgeDB\\Perlscripts\\log.txt") or die "log.txt: $!\n";

foreach my $clubres ('results','Corvallis_results','Albany_results','NewDeal_results') {
	foreach my $year (2010..2021) {
		next if $year < 2018 and $clubres =~ /_results/;
		next if $year > 2017 and $clubres eq 'results';
		foreach my $mo (1..12) {

		# debug
		#next unless ($clubres eq 'results' and $year == 2015 and $mo ==3); # limit the sample for debug

			my $month = sprintf "%02u", $mo;
			my $path = $home . $clubres . "\\" . "$year"."\\"."$month";
		
			print LOG "globbing $path\\\*.json\n";

			my @files = glob ("$path\\*.json") ;
			push @jsonf,@files;

		}
	}
}
# print join ("\n",sort @jsonf), "\n";

# %player fields Carryover, SectTableDir, Total unused
my @player_Fields  = ( 
	'GameId', 'club', 'player/pair/team', 
	'player1', 'pnum1', 'player2', 'pnum2', 
	'player3', 'pnum3', 'player4', 'pnum4',
	'player5', 'pnum5', 'player6', 'pnum6',
 	'Flt', 'Pct', 'Score', 
	'Award1', 'Color1', 'Award2', 'Color2', 'Reason', 
	'Rnk1S', 'Rnk2S', 'Rnk3S', 
	'Rnk1O', 'Rnk2O', 'Rnk3O', 'Adjust');

# %boards fields
# for each board, I want to add fields 'GameId' and 'club' to the db, even though 
# they are not in the hash.  Add these keys as well as all of the resultsfields to the 
# top-level 'boards' hash in the board loop.  
my @HandsDDFields = ( 'GameId', 'club', 'board_id', 'deal', 'gibdd', 'parNS', 'parEW', 
	'totalTrumps', 'totalTricks', 'parContract0', 'parContract1', 'parContract2' );
# 'deal' field: String begins with "W:"; fields separated by "."


# added [results] key/values to %boards to match the fields in the db
my @resultsFields = ('nsscore', 'nsmtchpts', 'ewmtchpts', 'nspair', 
	'ewpair', 'contractLevel', 'ContractDenom', 'Declarer', 'ContractResult', 'ETF', 'OL' ) ;

# %event keys [hasPct, lastmod, isMultiSession, hasOverallRanks, finalAwards not used]
# want to add 'GameId' field to the table for each section, even though not in the hash.
# N.B. must break out the @%event{'sections'} array into individual 'section's in a loop
my @eventFields = ( 'GameId', 'club', 'datestr', 'event', 'session', 'gametype', 'rating', 
	'section', 'movement', 'director', 'nstrats', 'strats', 'max_mp1', 'max_mp2', 'max_mp3', 
	'top', 'clubnum', 'sanction' ) ; 

my $header ;

open (EVENTS,  ">G:\\Documents\\bridge\\BridgeDB\\csv\\events.csv")  or die "events.csv: $!\n";
$header = (join ",", @eventFields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print EVENTS $header ;

open (PLAYERS, ">G:\\Documents\\bridge\\BridgeDB\\csv\\players.csv")   or die "players.csv: $!\n";
$header = (join ",", @player_Fields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print PLAYERS $header ;

open (HANDSDD, ">G:\\Documents\\bridge\\BridgeDB\\csv\\handsdd.csv") or die "handsdd.csv: $!\n";
$header = (join ",", @HandsDDFields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print HANDSDD $header ;

open (RESULTS, ">G:\\Documents\\bridge\\BridgeDB\\csv\\results.csv") or die "results.csv: $!\n";
$header = "GameId,club,board_id,rnd," . (join ",", @resultsFields) . "\n"; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print RESULTS $header ;

foreach my $jf (sort byGameId @jsonf) {
	# foreach my $jf (@jsonf) 
	print LOG "JSON file: $jf\n";
	
	my $GameID ;
	($GameId) = $jf =~ /.*\\(.*)\.json$/i ;

	if ( $GameId !~ /\d{6}\D{2,}/ ) {
		print STDERR "GameId $GameId\.json filename not formatted correctly - skipping\n";
		next ;
	}

	open (JSON, $jf) or die "\"$jf\": $!\n\n";
	my $biggulp = <JSON> ;
	$biggulp =~ s/null/""/g ; # decode_json has a problem with "null" arguments
	my $hashref = decode_json($biggulp) ; # top level anonymous hash ref
	
	my %json   = %{$hashref} ;
	next if not exists $json{'event'} ; # corrupt json file?

	# top level hash keys: 'pairs', 'boards', 'event', 'version',
	# 'creator', ...

	my %event  = %{$json{'event'}};
	
	# next if $event{'gametype'} =~ /teams/i ; # skip team games? - no hands, no BWS file
	# next if $event{'rating'} =~ /sectional/i ; # skip sectionals?

	# PAIRS, INDY
	my (%pairs, %boards, %teams, %players) ;
	%pairs  = %{$json{'pairs'}} if defined $json{'pairs'};
	%boards = %{$json{'boards'}} if defined $json{'boards'};
	# TEAMS
	%teams  = %{$json{'teams'}} if defined $json{'teams'};
	%players= %{$json{'players'}} if defined $json{'players'};

	my (@pair_ids, @board_ids, @team_ids, @team_players ) ;
	
	@pair_ids  = sort alpha keys %pairs ;
	@board_ids = sort numerically keys %boards ;
	@team_ids  = sort keys %teams ;
	# @team_ids  = sort numerically keys %teams ; # not always numeric
	
	$event{'movement'} = "undef" if not defined $event{'movement'} ; # ???
	($event{'movement'}) = $event{'movement'} =~ /([\w ]+)/; #trim off \r

	# bandaid for ACBLmerge inconsistency
	$event{'session'} = $event{'gameformat'} 
		if $event{'gametype'} eq 'teams' ;# VICTORY POINTS or WIN/LOSS
	
	$event{'GameId'}  = $GameId ; 
	
	# expand the mplimits list into separate fields
	my $mplimitsref  = $event{'mplimits'} ;
	my @addedkeys = ('max_mp1', 'max_mp2', 'max_mp3') ; # add these db fields not in orig hash
	foreach my $indx (0 .. scalar @{$mplimitsref}-1 ) {
		$event{$addedkeys[$indx]} = $mplimitsref->[$indx] ;
		#print "\$event\{addedkeys\[indx\]\}  = $mplimitsref->[$indx]\n" ;
	}
	
	# Misc cleanup stuff the event table for each section - except
	# sometimes there's no list of section(s), like all team games,
	# including home-style pairs

	my $sectionlistref ;
	if ( defined $event{'sections'} ) {
		$sectionlistref = $event{'sections'} ;
	} else {
		# Homestyle pairs have this deficiency -  no $event{'sections'}
		# array
		# print STDERR "\tarray \@event{'sections'} undefined for $jf\n" ;
		$sectionlistref->[0] = 'A' ; # how hard can this be?
	}
	# a small number of the json indy games decode the strats
	# incorrectly: 'nstrats'>50 and 'strats'="A[BC],---,--- ... --," 
	# fix that here
	if ( $event{'gametype'} eq 'indy' ) {
		$event{'strats'} =~ s/^(\w{1,3}),.*/$1/; # keep only the first 1-3 characters 
	}
	# fix the lack of strats in team games
	if ( $event{'gametype'} eq 'teams' ) {
		$event{'nstrats'} = scalar @{$mplimitsref} ; # num strats = # mplimits
	}
	# movement undefined for team game - insert either Homestyle Pairs
	# or Swiss Teams, depending on the number of players in the team
	if ( $event{'gametype'} eq 'teams' ) {
		$event{'movement'} = scalar @{$teams{'1'}{'players'}} > 2 ?
														"Swiss teams" : "Homestyle Pairs";
	}


	# EVENTS table
	# print join " ", @{$sectionlistref}, "\n" if 0+@{$sectionlistref}>0 ;
	foreach my $indx ( 0 .. scalar @{$sectionlistref}-1 ) {
		$event{'section'} = $sectionlistref->[$indx] ; # add this key
		foreach my $field (@eventFields) {
			$event{$field} = "" if not defined $event{$field} ;
			$event{$field} =~ s/,/ /g; # remove stoopid commas
 			if ($event{'club'} eq "" ) { # sheesh
				$event{'club'}  = "Corvallis Duplicate Bridg" ; # almost always right except ...
				$event{'club'}  = "Albany Duplicate Bridge C" if $event{'GameId'} eq '210909AA';
			}
			# thanks, Dick
			$event{'club'} =~ s/Albany Corvallis Bridge C/Corvallis Duplicate Bridg/ ;
			$event{'event'} =~ s///g; # stray character crept in 06/19
			#print ",\%event\{field\} = $event{$field}" ;
			print EVENTS "$event{$field}, " ;
		}
		print EVENTS "\n";
	}
	
	# PAIR GAMES, including INDY GAMES
	# print join " ", @player_Fields, "\n";
	foreach my $pair (@pair_ids) {
		# add these fields to players table
		$pairs{$pair}{'player/pair/team'} = $pair ;
		$pairs{$pair}{'club'}             = $event{'club'} ;
		$pairs{$pair}{'GameId'}           = $GameId ; 
	
		# For Inst Matchpoint, STaC, NAP & GNT events, gold, red silver and black
		# points are awarded.  Split the Award field(s) if there is a comma
		# and split again by space. Assign multiple awards to Award1/Color1
		# & Award2/Color2
		my $awardstring = $pairs{$pair}{'Awards'}; # keep a copy
		if ( $awardstring =~ /\d+/ ) { # if some award
			my @multipleAwards = split /,/, $awardstring ; # may be > 1
			( $pairs{$pair}{'Award1'}, $pairs{$pair}{'Color1'} ) = split / /, $multipleAwards[0] ;
			( $pairs{$pair}{'Award2'}, $pairs{$pair}{'Color2'} ) = split / /,
			$multipleAwards[1] if defined $multipleAwards[1] ; # max 2, mercifully
		}
		$event{'rating'} =~ s/,//g; # remove any stoopid commas
		$pairs{$pair}{'Color1'} = "Silver" if $awardstring and $event{'rating'} =~ /stac/i ;
		$pairs{$pair}{'Color1'} = "Blk" if $awardstring and 
			not defined $pairs{$pair}{'Color1'} ; # set default color
		foreach my $field (@player_Fields) {
			$pairs{$pair}{$field}="" if not defined $pairs{$pair}{$field} ;
			$pairs{$pair}{$field} =~ s/,//g; # remove any commas
			# print ",\%pair\{$pair\}\{$field\} : $pairs{$pair}{$field}";
			print PLAYERS "$pairs{$pair}{$field}, ";
		}
		print PLAYERS "\n";
	}
	
	# TEAM GAMES
	# For certain games, mulitple color awards are possible, and
	# depending on how many rounds each player played in, the award may
	# vary by team player.  Yuck.  Split the Award field for a comma and
	# then split again by space if found.  Assign multiple awards to
	# Award1/Color1 & Award2/Color2.
	#
	# Rearrange the %team hash to add award to each player, so that each
	# player in the team hash has 'player1'/'pnum1'/'Award123/Color123'
	# hashes.  (Teams have no 'Flt', 'pct', 'Score', Rank or Reason
	# keys, due to a deficiency in ACBLgamedecode.pm.  Depending on how
	# much ambition I can muster, I may address this issue.)  When done
	# with all players on the team, compare their awards.  If, in any
	# team, one player's award is different from another player's award,
	# write a separate record for each player on the team.  Otherwise,
	# one record/team will be ok.  More yuck.  If no award color is
	# named, the default color is 'Blk'.
	foreach my $team (@team_ids) {
		# add these keys to each team's row
		$teams{$team}{'player/pair/team'}= $team ; 
		$teams{$team}{'club'}						 = $event{'club'} ;
		$teams{$team}{'GameId'}          = $GameId ; 

		# for each team, put each player & pnum & their award into arrays 
		my (@pnums, $awardstring, @multipleAwards, %AwardHash) ;

		# add these keys to the %teams{$team} hash for each player from info in
		# the %players hash: 
		# $teams{$team}-->{'player1'} 
		# $teams{$team}-->{'pnum1'}
		#
		# To do this I must "build" each of the key names, "player1" &
		# "pnum1", by first traversing the players array.
		# Otherwise, you'd have to create up to 6 loops for each possible
		# player on the team, player1,2,3,4,5,player6

		foreach my $indx (1 .. scalar @{$teams{$team}{'players'}} ) {
			my $pname = $teams{$team}{'players'}->[$indx-1] ;
			my $playerkey = 'player' . $indx ; # 'player1', 'player2', etc
			my $pnumkey = 'pnum' . $indx ; # 'pnum1', 'pnum2', etc
			$teams{$team}{$playerkey} = $pname ; # add key 'playerx'=name
			$teams{$team}{$pnumkey}   = $players{$pname}{'pnum'} ; # add key 'pnumx'=num
			# repeat adding these keys to each player's own hash, just in case
			$teams{$team}{$pname}{$playerkey} = $pname ; # add key 'playerx'=name
			$teams{$team}{$pname}{$pnumkey}   = $players{$pname}{'pnum'} ; # add key 'pnumx'=num

			#debug
			#print "teams level keys-", join "\n", keys %{$teams{$team}}, 
			#	'player level keys-', join "\n", keys %{$teams{$team}{$pname}}, "\n";

			# add keys 'Award1' 'Color1' for playerx to 'playerx' hash as well as to
			# the $teams{$team} hash, preassuming each player earned the
			# same award
			if (exists $players{$pname}{'Award'} ) {
				$awardstring = $players{$pname}{'Award'}; # parse if necessary
			# if ( $awardstring =~ /\d+/ ) x # if some award
				if ( $awardstring =~ /,/ ) { # more than 1 pigmented award?
					@multipleAwards = split /,/, $awardstring ; # may be > 1
					( $teams{$team}{'Award1'}, $teams{$team}{'Color1'} ) = 
						split / /, $multipleAwards[0] ;
					( $teams{$team}{$pname}{'Award1'}, $teams{$team}{$pname}{'Color1'} ) = 
						split / /, $multipleAwards[0] ;

					( $teams{$team}{'Award2'}, $teams{$team}{'Color2'} ) = 
						split / /, $multipleAwards[1] ; 
					( $teams{$team}{$pname}{'Award2'}, $teams{$team}{$pname}{'Color2'} ) = 
						split / /, $multipleAwards[1] ; 
				} else { # since no comma
					$teams{$team}{'Award1'} = $players{$pname}{'Award'} ;
					$teams{$team}{$pname}{'Award1'} = $players{$pname}{'Award'} ;
					$teams{$team}{'Color1'} = 'Blk' ;
					$teams{$team}{$pname}{'Color1'} = 'Blk' ;
				}
			} else { 
					$teams{$team}{'Award1'} = 0 ;
					$teams{$team}{$pname}{'Award1'} = 0 ;
			}

			# Decision time: How many rows to create for this team?
			# If each team member received the same award, there's no need to
			# have a separate entry for each member of the team.  Otherwise,
			# each team member must have his/her own entry in the table.
			foreach my $plyr ( @{$teams{$team}{'players'}} ) {
				next if ! exists $players{$plyr}{'Award'} ;
				my $plyraward = $players{$plyr}{'Award'} ;
				$AwardHash{$team}{$plyraward} = $plyr ;
			}
		}

		# if each player has same award, then we need only one record per
		# team.  

		my @nAward = keys %AwardHash ;
		if (scalar @nAward == 1 ) { 
			foreach my $field (@player_Fields) {
				$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
				$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
				# print ",\%teams\{team\}\{field\} : $teams{$team}{$field}";
				print PLAYERS "$teams{$team}{$field}, ";
			}
		print PLAYERS "\n";
		} else { # if each player has a unique award, write a record for
						 # each player
			foreach my $plyr (@{$teams{$team}{'players'}} ) {
				foreach my $field (@player_Fields) {
					$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
					# Get following fields from $teams{$team} hash
					if ($field eq 'GameId' or $field eq 'club' or $field eq
									'player/pair/team' ) { 
						$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
						print PLAYERS "$teams{$team}{$field}, ";
					} 
					# Rest of the fields from $teams{$team}{$plyr} hash
					$teams{$team}{$plyr}{$field}="" 
						if not defined $teams{$team}{$plyr}{$field} ;
					$teams{$team}{$plyr}{$field} =~ s/,/ /g; # remove stoopid commas
					# print ",\%teams\{team\}\{plyr\}\{field\}: $teams{$team}{$plyr}{$field}";
					print PLAYERS "$teams{$team}{$plyr}{$field}, ";
				}
			}
			print PLAYERS "\n";
		}
	}
	
	# HANDS table entries/board
	foreach my $bdnum (@board_ids) {
		#print "board $bdnum\n" ;
		$boards{$bdnum}{'GameId'} = $GameId ;
		$boards{$bdnum}{'board_id'} = $bdnum ; # add these fields
		$boards{$bdnum}{'club'}     = $event{'club'} ;
		if ( defined $boards{$bdnum}{'parContracts'}[0] ) {
		$boards{$bdnum}{'parContract0'} =
			$boards{$bdnum}{'parContracts'}[0] }
		if ( defined $boards{$bdnum}{'parContracts'}[1] ) {
		$boards{$bdnum}{'parContract1'} =
			$boards{$bdnum}{'parContracts'}[1] }
		if ( defined $boards{$bdnum}{'parContracts'}[2] ) {
		$boards{$bdnum}{'parContract2'} =
			$boards{$bdnum}{'parContracts'}[2] }
		# add some more keys to create db fields
		foreach my $field (@HandsDDFields) {
			$boards{$bdnum}{$field} = "" if not defined $boards{$bdnum}{$field} ;
			if ($field eq 'gibdd') {
				print HANDSDD "'$boards{$bdnum}{$field}', "; # defeat integer conversion
			}	else {
				print HANDSDD "$boards{$bdnum}{$field}, ";
			}
		}
		print HANDSDD "\n";

		# RESULTS table entries/board
		if ( not exists $boards{$bdnum}{'results'} ) {
			print STDERR "resultsref not found for board $bdnum, $jf\n" ;
			next;
		}
		my $resultsref = $boards{$bdnum}{'results'}; # array ref
		my $numrnds = scalar @{$resultsref} ;
		foreach my $rnd (0 .. ($numrnds-1) ) {
			#print "round $rnd #results =", scalar @{$resultsref->[$rnd]},"\n";
			#print "not exists $GameId $bdnum $rnd\n" if not defined @{$resultsref->[$rnd]}[0] ;
			print RESULTS "$GameId, $event{'club'}, $bdnum, ", $rnd+1, ", ";
			# remove "N" from nspair and remove "E" from ewpair 
			${$resultsref->[$rnd]}[3] =~ s/N//; # nspair num
			${$resultsref->[$rnd]}[4] =~ s/E//; # ewpair num
			print RESULTS join ",", @{$resultsref->[$rnd]}, "\n";
		}
	}
}


sub numerically {$a <=> $b};
sub alpha {$a cmp $b};
sub byGameId {
  # probably very costly in cpu effort

	my ($cluba, $clubb, $GameIda, $GameIdb);
	#$_ = $a ;
	#($cluba, $GameIda ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	#$_ = $b ;
	#($clubb, $GameIdb ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	($cluba, $GameIda ) = $a =~ /\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	($clubb, $GameIdb ) = $b =~ /\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;

	$GameIda cmp $GameIdb
						||
	$cluba cmp $clubb 
};

#!/usr/bin/perl -w
#
# Open the JSON files in
# albanycorvallisbridgeclub.org\game_scores\regression\...\*.json and
# get the fields required to build an eventDB consisting of 4 tables:
# Events, Players, HandsDDS, Results.  The JSON files include 3 top
# level hashes: event, players, & boards (hands). Unused top level
# hashes: 'creator', 'version'
#
# Because I'm such a newbie to db's I did not initially understand the need for a unique column in
# the db, usually named, 'id'.  When the db is created, you specify that field as "Auto-Increment"
# and then you forget about it.  The db will increment its value as you load the data.  BUT, you
# can't just forget about that column - you must specify a column of NULL when you load the data.
# This means the "header" rows must have a column named 'id', and each row must have a blank entry
# where you put 'id'.  So put the 'id' at the end of each header row.  

my $thisyear = (localtime)[5] + 1900 ;

use JSON::PP qw(decode_json) ;

my $home  =
"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\regression\\";

chdir $home or die "Can't cd to $home: $!\n";

open (LOG, ">H:\\Documents\\bridge\\BridgeDB\\Perlscripts\\log.txt") or die "log.txt: $!\n";
foreach my $clubres ('results','Corvallis_results','Albany_results','NewDeal_results') {
	foreach my $year (2010..$thisyear) {
		next if $year < 2018 and $clubres =~ /_results/;
		next if $year > 2017 and $clubres eq 'results';
		foreach my $mo (1..12) {

		# debug - limit the sample for debug
		next unless ($clubres eq 'results' and $year == 2010 and $mo == 10 ); 

			my $month = sprintf "%02u", $mo;
			my $path = $home . $clubres . "\\" . "$year"."\\"."$month";
		
			# print LOG "globbing $path\\\*.json\n";

			my @files = glob ("$path\\*.json") ;
			push @jsonf,@files;

		}
	}
}
# print join ("\n",sort @jsonf), "\n";

# hash %player keys Carryover, SectTableDir, Total unused
# for pairs
my @player_Fields  = ( 
	'GameId', 'club', 'player_pair_team', 
	'player1', 'pnum1', 'player2', 'pnum2', 
	'player3', 'pnum3', 'player4', 'pnum4',
	'player5', 'pnum5', 'player6', 'pnum6',
 	'Flt', 'Pct', 'Score', 
	'Award1', 'Color1', 'Award2', 'Color2', 'Reason', 
	'Rnk1S', 'Rnk2S', 'Rnk3S', 
	'Rnk1O', 'Rnk2O', 'Rnk3O', 'Adjust',
	'id' ); # Add quals sometime in the future?  
					# Then add them to ACBLmerge.pl

# for teams, because I'm careless
my @team_Fields  = ( 
	'GameId', 'club', 'player_pair_team', 
	'player1', 'pnum1', 'player2', 'pnum2', 
	'player3', 'pnum3', 'player4', 'pnum4',
	'player5', 'pnum5', 'player6', 'pnum6',
 	'Flt', 'Pct', 'Score', 
	'Award1', 'Color1', 'Award2', 'Color2', 'Reason', 
	'RnkS1', 'RnkS2', 'RnkS3', 
	'RnkO1', 'RnkO2', 'RnkO3', 'Adjust',
	'id' ); # Add quals sometime in the future?  
					# Then add them to ACBLmerge.pl

# table %boards fields
# for each board, I want to add fields 'GameId' and 'club' to the table, even though 
# they are not in the JSON hash.  Add the following keys to the resultsfields in the 
# top-level 'boards' hash in the board loop.  
my @HandsDDFields = ( 'GameId', 'club', 'board_id', 'deal', 'gibdd', 'parNS', 'parEW', 
	'totalTrumps', 'totalTricks', 'parContract0', 'parContract1', 'parContract2', 'id' );
# N.B. 'deal' field: String usually begins with "W:"; fields separated by "."

# table results: fields added: key/values to %boards to match the fields in the table
my @resultsFields = ('nsscore', 'nsmtchpts', 'ewmtchpts', 'nspair', 'ewpair', 
	'contractLevel', 'ContractDenom', 'Declarer', 'ContractResult', 'ETF', 'round', 'OL', 'top', 'id' ) ;

# %event keys [hasPct, lastmod, isMultiSession, hasOverallRanks, finalAwards not used]
# add 'GameId' field to the table for each section, even though not in the hash.
# N.B. must break out the @%event{'sections'} array into individual sections in a loop
my @eventFields = ( 'GameId', 'club', 'datestr', 'event', 'session', 'gametype', 'rating', 
	'section', 'movement', 'rounds', 'director', 'nstrats', 'strats', 'max_mp1', 'max_mp2', 'max_mp3', 
	'top', 'clubnum', 'sanction', 'id' ) ; 

my $header ;

open (EVENTS,  ">H:\\Documents\\bridge\\BridgeDB\\csv\\events.csv")  or die "events.csv: $!\n";
$header = (join ",", @eventFields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print EVENTS $header ;

open (PLAYERS, ">H:\\Documents\\bridge\\BridgeDB\\csv\\players.csv")   or die "players.csv: $!\n";
$header = (join ",", @player_Fields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print PLAYERS $header ;

open (HANDSDD, ">H:\\Documents\\bridge\\BridgeDB\\csv\\handsdd.csv") or die "handsdd.csv: $!\n";
$header = (join ",", @HandsDDFields) . "\n" ; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print HANDSDD $header ;

open (RESULTS, ">H:\\Documents\\bridge\\BridgeDB\\csv\\results.csv") or die "results.csv: $!\n";
$header = "GameId,club,board_id," . (join ",", @resultsFields) . "\n"; # header row
$header =~ s/,\n$/\n/; # trim trailing comma
print RESULTS $header ;

# Use this A of lists to find pnums for players with assigned pnum
open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\namenumCityStCountry\.csv") or die "namenumCityStCountry\.csv: $!\n";
my @pnumname; 
while (<PL>) {
	my ($n,$f,$l) = split ',', $_, 4; # num, first, last - discard 'city', 'state' & 'country'
	push (@pnumname, [$n,$f,$l] ); # the list is an anonymous array
}

my @sortedpnumname = sort bylastname @pnumname;

#debug
@jsonf=();
push (@jsonf,"C:\\ACBLSCOR\\GAMEFILE\\220315\.dump\.json");
foreach my $jf (sort byGameId @jsonf) {

	print LOG "JSON file: $jf\n";
	
	my $GameID ;
	($GameId) = $jf =~ /.*\\(.*)\.json$/i ;

	if ( $GameId !~ /\d{6}\D{2,}/ ) {
		print STDERR "GameId $GameId\.json filename not formatted correctly - skipping\n";
		next ;
	}

	open (JSON, $jf) or die "\"$jf\": $!\n\n";
	my $biggulp = <JSON> ; # N.B. this reads only 1 line from the JSON file, but since there're 
	                       # no crlf's, it gets everything
	$biggulp =~ s/null/\"\"/g ; # decode_json has a problem with "null" arguments-replace with ""
															# rather than nothing
	#$biggulp =~ s/\n/""/g ; # remove CR & LF if you edited the json file
	# my $hashref = decode_json($biggulp) ; # top level anonymous hash ref
	my $arrayref = decode_json($biggulp) ; # top level anonymous hash ref

	my @eventlist = @{$arrayref}[0] ;
	foreach my $evt (@eventlist) { # only 1 top-level anonymous array
		print join ",",keys (%$evt), "\n";
		%gm = %$evt;
		print "keys of this event ",join ",",keys(%gm),"\n";
		print "data from this event ",$gm{'filename'},$gm{'decode_format_version'},"\n";
		print "first event_name: ",$gm{'event'}[0]{'event_name'},"\n";
		my %evt1 = %{$gm{'event'}[0]} ;
		my %evt2 = %{$gm{'event'}[0]} ;
		print "event1 items:",
		"$evt1{'club'}, $evt1{'strat'}[0]{'LM_eligibility'}, $evt1{'strat'}[1]{'letter'}, $evt1{'director'}, $evt1{'nstrats'},\n";
		print "event2 items:",
		"$evt2{'club'}, $evt2{'strat'}[0]{'LM_eligibility'}, $evt2{'strat'}[0]{'letter'}, $evt2{'rating'}, $evt2{'nstrats'},\n";
	}

	exit;

	# debug
	# print "decode response $hashref values(@$hashref)\n";
	
	#my %json   = %{$hashref} ;
	#next if not exists $json{'event'} ; # corrupt json file?

	# top level hash keys: 'pairs', 'boards', 'event', 'version',
	# 'creator', ...

	my %event  = %{$json{'event'}};
	
	# PAIRS, INDY
	my (%pairs, %boards, %teams, %players) ;
	%pairs  = %{$json{'pairs'}} if defined $json{'pairs'};
	%boards = %{$json{'boards'}} if defined $json{'boards'};
	# TEAMS
	%teams  = %{$json{'teams'}} if defined $json{'teams'};
	%players= %{$json{'players'}} if defined $json{'players'};

	($event{'movement'}) = $event{'movement'} =~ /([\w\- ]+)/ 
	   if defined $event{'movement'} ; #trim off \r

	# bandaid for ACBLmerge inconsistency
	$event{'session'} = $event{'gameformat'} 
		if $event{'gametype'} eq 'teams' ;# could be VICTORY POINTS or WIN/LOSS
	
	$event{'GameId'}  = $GameId ; 
	
	# Misc cleanup stuff the event table for each section - except
	# sometimes there's no list of section(s), like all team games,
	# including home-style pairs
	
	# expand the mplimits list into separate fields
	my $mplimitsref  = $event{'mplimits'} ;
	my @addedkeys = ('max_mp1', 'max_mp2', 'max_mp3') ; # add these db fields not in orig hash
	foreach my $indx (0 .. scalar @{$mplimitsref}-1 ) {
		$event{$addedkeys[$indx]} = $mplimitsref->[$indx] ;
	}

	my $sectionlistref ;
	if ( defined $event{'sections'} ) {
		$sectionlistref = $event{'sections'} ;
	} else {
		# HomeStyle pairs have this deficiency -  no $event{'sections'}
		# array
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
	# or Swiss Teams, depending on the number of the number of players on the team
	if ( $event{'gametype'} eq 'teams' ) {
		my @listofteams = keys %teams;
		my $firstTeamIcomeTo = $listofteams[0]; #teams do not always start at 1
		if (scalar @{$teams{$firstTeamIcomeTo}{'players'}}  > 2 ) {
			$event{'movement'} = "Swiss teams"; 
		} else {
			$event{'movement'} = "HomeStyle Pairs";
		}
	}

	$event{'rating'} =~ s/,//g; # remove any stoopid commas

	# EVENTS table
	foreach my $indx ( 0 .. scalar @{$sectionlistref}-1 ) {
		$event{'section'} = $sectionlistref->[$indx] ; # add this key
		foreach my $field (@eventFields) {
			$event{$field} = "" if not defined $event{$field} ;
			$event{$field} =~ s/,/ /g; # remove stoopid commas
 			if ($event{'club'} eq "" ) { # sheesh
				$event{'club'}  = "Corvallis Duplicate Bridg" ; # almost always right except ...
				$event{'club'}  = "Albany Duplicate Bridge C" if $event{'GameId'} eq '210909AA';
			}
			$event{'club'} =~ s/Albany Corvallis Bridge C/Corvallis Duplicate Bridg/ ;
			$event{'event'} =~ s///g; # stray character crept in 06/19
			print EVENTS $field eq 'id' ? "$event{$field}" : "$event{$field}, " ;
		}
		print EVENTS "\n";
	}
	

	# PAIR GAMES, including INDY GAMES
	foreach my $pair (sort byId keys %pairs ) {
		my $awardstring ;

		# add these fields to players table
		$pairs{$pair}{'player_pair_team'} = $pair ;
		$pairs{$pair}{'club'}             = $event{'club'} ;
		$pairs{$pair}{'GameId'}           = $GameId ; 
	
		$awardstring = $pairs{$pair}{'Awards'};
		if ($awardstring) {
			(	$pairs{$pair}{'Color1'},
				$pairs{$pair}{'Award1'},
				$pairs{$pair}{'Color2'},
				$pairs{$pair}{'Award2'} ) = parseAward ($awardstring);

		# Odd details
			$pairs{$pair}{'Color1'} = "Silver" if ($event{'rating'} =~ /stac/i) or
						($event{'rating'} =~ /sectional/i) ;
			# $pairs{$pair}{'Color1'} = "Blk" if $pairs{$pair}{'Color1'} eq '' ; # unnecessary; 
			# done in parseAward
		}

		if ( $event{'gametype'} =~ /BAM/i ) {
			$pairs{$pair}{'player1'} = $pairs{$pair}{'players'}[0] ;
			$pairs{$pair}{'pnum1'} 	 = $pairs{$pair}{'pnums'}[0] ;
			$pairs{$pair}{'player2'} = $pairs{$pair}{'players'}[1] ; 
			$pairs{$pair}{'pnum2'} 	 = $pairs{$pair}{'pnums'}[1] ;
			$pairs{$pair}{'player3'} = $pairs{$pair}{'players'}[2] ; 
			$pairs{$pair}{'pnum3'} 	 = $pairs{$pair}{'pnums'}[2] ;
			$pairs{$pair}{'player4'} = $pairs{$pair}{'players'}[3] ; 
			$pairs{$pair}{'pnum4'}   = $pairs{$pair}{'pnums'}[3] ;
		}

		foreach my $field (@player_Fields) {
			$pairs{$pair}{$field}="" if not defined $pairs{$pair}{$field} ;
			$pairs{$pair}{$field} =~ s/,//g; # remove any commas
			# debug
			# print ",\%pair\{$pair\}\{$field\} : $pairs{$pair}{$field}";
			if ( ($field eq 'pnum1') or ($field eq 'pnum2') or ($field eq 'pnum3') or ($field eq 'pnum4')) {
				if ($pairs{$pair}{'pnum1'} eq '') { # see if we have a pnum for player1
					$pairs{$pair}{'pnum1'} = getpnum($pairs{$pair}{'player1'}) ;
				}
				if (defined $pairs{$pair}{'player2'} ) { # indy games have no player2s!
					if ($pairs{$pair}{'pnum2'} eq '') { # see if we have a pnum for player2
						$pairs{$pair}{'pnum2'} = getpnum($pairs{$pair}{'player2'}) ;
					}
				}
				# how can a pair have 'player3' and 'player4' ? BAM!
				if (defined $pairs{$pair}{'player3'} ) {
					if ($pairs{$pair}{'pnum3'} eq '' and $pairs{$pair}{'player3'}) { # see if we have a pnum for player3
						$pairs{$pair}{'pnum3'} = getpnum($pairs{$pair}{'player3'}) ;
					}
				}
				if (defined $pairs{$pair}{'player4'} ) {
					if ($pairs{$pair}{'pnum4'} eq '' and $pairs{$pair}{'player4'}) { # see if we have a pnum for player4
						$pairs{$pair}{'pnum4'} = getpnum($pairs{$pair}{'player4'}) ;
					}
				}
			}
			print PLAYERS $field eq 'id' ? "$pairs{$pair}{$field}" : "$pairs{$pair}{$field}, ";
		}
		print PLAYERS "\n";
	}
	
	# TEAM GAMES, including HomeStyle Pairs (I guess)
	# For certain games, mulitple color awards are possible, and depending
	# on which rounds each player played in, the award may vary by team
	# player.  Yuck.  Split the Award field for a comma and then split
	# again by space if found.  Assign awards per team as if all players
	# received the same award, put also assign awards per player to the
	# %teams{$team}{$plyr} hash: 'Award1'/'Color1' & 'Award2'/'Color2'.
	#
	# Teams have no 'Flt', 'pct', 'Score', Rank or Reason
	# keys, due to a deficiency in ACBLgamedecode.pm.  Depending on how
	# much ambition I can muster, I may address this issue.  
	#
	# Well, I DID add those fields for teams which was a chore.  Then I botched
	# the rank - pairs have both section and overall ranks of Rnk1S,Rnk2S,Rnk3S
	# and Rnk1O,2O,3O.  When I implemented ranking for teams I called them 
	# RnkO1, RnkO2 and Rnk03.  Well, the intent is clear ...  Now let's stuff
	# team results with those missing values.
	#
	# When done with all players on the team, compare their awards.  If, in any
	# team, one player's award is different from another player's award,
	# write a separate record for each player on the team.  Otherwise,
	# one record/team will be ok.  More yuck.
	unless ( $event{'gametype'} =~ /BAM/i ) { # not made for a BAM game despite 
																	 					# the existence of a %team hash
	foreach my $team (sort byId keys %teams) {
		my ($awardstring, %AwardHash) ;

		# add these keys to each team's row
		$teams{$team}{'player_pair_team'}= $team ; 
		$teams{$team}{'club'}						 = $event{'club'} ;
		$teams{$team}{'GameId'}          = $GameId ; 

		# We can now fill in Pct for teams since I added 'rounds' to the event 
		# hash for team games, for Victory Point team games, anyway.  Since we
		# always play 20VP scoring, the possible score =20 * $rounds.  Now we can 
		# calculate Pct for VICTORY POINT games.  For WIN-LOSS, knowing the # rounds also
		# allows Pct to be calculated.
		# "session" is where I decided to stuff either "WIN-LOSS" or "VICTORY POINT" for the
		# chosen scoring method.  Sheesh.
		# For Homestyle pairs, there are always 3 rounds.
		if ( $event{'rounds'} =~ /\d+/ ) {
			if ( $event{'session'} =~ /WIN-LOSS/ ) {
				$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / ($event{'rounds'}));
			}
			if ( $event{'session'} =~ /VICTORY/ ) {
				$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / (20*$event{'rounds'}));
			}
		}
		if ( $event{'movement'} =~ /HomeStyle Pairs/i ) {
			$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / 4 );
			# debug
			# print "/tHStyle pairs team $team Score $teams{$team}{'Score'} Pct $teams{$team}{'Pct'}\n";
		}

		# add redundant keys to the %teams{$team} hash for each player from
		# info in the %players hash: 
		# $teams{$team}-->{'player1'} {'player2'} ...
		# $teams{$team}-->{'pnum1'}   {'pnum2'} ...
		#
		# To do this "build" each of the to-be-added keys, "player1" &
		# "pnum1", by first traversing the players array in %teams.
		# Otherwise, you'd have to create up to 6 loops for each possible
		# player on the team, player1,2,3,4,5,player6

		foreach my $indx (1 .. scalar @{$teams{$team}{'players'}} ) {
			my $pname = $teams{$team}{'players'}->[$indx-1] ;
			my $playerkey = 'player' . $indx ; # 'player1', 'player2', etc
			my $pnumkey = 'pnum' . $indx ; # 'pnum1', 'pnum2', etc
			$teams{$team}{$playerkey} = $pname ; # add key 'playerx'=name
			$teams{$team}{$pnumkey}   = $players{$pname}{'pnum'} ; # add key 'pnumx'=num
			# repeat adding these keys to each player's own hash, just in case
			$teams{$team}{$pname}{$playerkey} = $pname ;
			$teams{$team}{$pname}{$pnumkey}   = $players{$pname}{'pnum'} ;
			# "Nick Warden" :{"Award":"0.14 Gold,2.56 Blk", "pnum":"2173700"} two colors
			# or 
			# "Cheryl Baker":{"Award":"5.00 (A)",           "pnum":"8696667"} one color + 'Reason'

			# presuppose each team member has the same award
			# but add additional keys 'Award1' 'Color1' for playerx to 'teams' hash 
			$awardstring = $players{$pname}{'Award'}; # N.B. 'Award' NOT 'Awards'
			if ($awardstring =~ /\((\w)\)/) { # find (A) ?
				$teams{$team}{$pname}{'Reason'} = 'O' . $1; # assume Overall
				$teams{$team}{'Reason'} = 'O' . $1; # assume Overall
			}
			if ($awardstring) {
				# add each player award to the team hash; if each player has unique award, 
				# record player award, otherwise, just use the (repeated) player award
				(	$teams{$team}{'Color1'},
					$teams{$team}{'Award1'},
					$teams{$team}{'Color2'},
					$teams{$team}{'Award2'} ) = parseAward ($awardstring) if $awardstring;

				$teams{$team}{'Color1'}='Silver' if ($event{'rating'} =~ /stac/i) or 
						($event{'rating'} =~ /sectional/i) ;

				(	$teams{$team}{$pname}{'Color1'},
					$teams{$team}{$pname}{'Award1'},
					$teams{$team}{$pname}{'Color2'},
					$teams{$team}{$pname}{'Award2'} ) = parseAward ($awardstring) if $awardstring;

				$teams{$team}{$pname}{'Color1'}='Silver' if ($event{'rating'} =~ /stac/i) or 
						($event{'rating'} =~ /sectional/i) ;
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

		# if each player on the team has same award, then there will be only one 
		# unique key in the %AwardHash, so we'll find only one record per team.  

		my @nAward = keys %AwardHash ;
		if (scalar @nAward == 1 ) { # all players have the same award
			foreach my $field (@team_Fields) {
				$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
				$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
				if ( ($field eq 'pnum1') or ($field eq 'pnum2') or ($field eq 'pnum3') or 
						 ($field eq 'pnum4') or ($field eq 'pnum5') or ($field eq 'pnum6') ) {
					if ($teams{$team}{'pnum1'} eq '') { # see if we have a pnum for player1
						$teams{$team}{'pnum1'} = getpnum($teams{$team}{'player1'}) ;
					}
					if (defined $teams{$team}{'player2'} ) {
						if ($teams{$team}{'pnum2'} eq '') { # see if we have a pnum for player2
							$teams{$team}{'pnum2'} = getpnum($teams{$team}{'player2'}) ;
						}
					}
					if (defined $teams{$team}{'player3'} ) {
						if ($teams{$team}{'pnum3'} eq '') { # see if we have a pnum for player3
							$teams{$team}{'pnum3'} = getpnum($teams{$team}{'player3'}) ;
						}
					}
					if (defined $teams{$team}{'player4'} ) {
						if ($teams{$team}{'pnum4'} eq '') { # see if we have a pnum for player4
							$teams{$team}{'pnum4'} = getpnum($teams{$team}{'player4'}) ;
						}
					}
					if (defined $teams{$team}{'player5'} ) {
						if ($teams{$team}{'pnum5'} eq '' and $teams{$team}{'player5'} ) { # see if we have a pnum for player5
							$teams{$team}{'pnum5'} = getpnum($teams{$team}{'player5'}) ;
						}
					}
					if (defined $teams{$team}{'player6'} ) {
						if ($teams{$team}{'pnum6'} eq '' and $teams{$team}{'player6'} ) { # see if we have a pnum for player6
							$teams{$team}{'pnum6'} = getpnum($teams{$team}{'player6'}) ;
						}
					}
				}
				print PLAYERS $field eq 'id' ? "$teams{$team}{$field}" : "$teams{$team}{$field}, ";
			}
			print PLAYERS "\n";
		} else { # if each player has a unique award, write a record for
						 # each player -- for club games, this has never happened
			foreach my $plyr (@{$teams{$team}{'players'}} ) {
				foreach my $field (@team_Fields) {
					$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
					# Get following fields from $teams{$team} hash
					if ($field eq 'GameId' or 
							$field eq 'club' or 
							$field eq 'player_pair_team' ) { 
						$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
						print PLAYERS "$teams{$team}{$field}, ";
						next;
					} 
					# All other fields from $teams{$team}{$plyr} hash
					$teams{$team}{$plyr}{$field}="" 
						if not defined $teams{$team}{$plyr}{$field} ;
					$teams{$team}{$plyr}{$field} =~ s/,/ /g; # remove stoopid commas
					print PLAYERS $field eq 'id' ? "$teams{$team}{$plyr}{$field}" : "$teams{$team}{$plyr}{$field}, ";
				}
			}
			print PLAYERS "\n";
		}
	}
	}
	
	# HANDS table entries/board -- pairs only
	foreach my $bdnum (sort numerically keys %boards ) {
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
				print HANDSDD $field eq 'id' ? "$boards{$bdnum}{$field}" : "$boards{$bdnum}{$field}, " ;
			}
		}
		print HANDSDD "\n";

		if ( not exists $boards{$bdnum}{'results'} ) {
			print STDERR "resultsref not found for board $bdnum, $jf\n" ;
			next;
		}

		# RESULTS table essentially BWS data - pairs games only
		my $resultsref = $boards{$bdnum}{'results'}; # array ref
		my $numrnds = scalar @{$resultsref} ;
		foreach my $rnd (0 .. ($numrnds-1) ) {
			#print "round $rnd #results =", scalar @{$resultsref->[$rnd]},"\n";
			#print "not exists $GameId $bdnum $rnd\n" if not defined ${$resultsref->[$rnd]}[0] ;
			print RESULTS "$GameId, $event{'club'}, $bdnum, ";
			# remove "N" from nspair and remove "E" from ewpair 
			${$resultsref->[$rnd]}[3] =~ s/N//; # nspair num
			${$resultsref->[$rnd]}[4] =~ s/E//; # ewpair num
			# contract?
      ${$resultsref->[$rnd]}[5] = ' ' if (not defined ${$resultsref->[$rnd]}[5] ) ;
      ${$resultsref->[$rnd]}[6] = ' ' if (not defined ${$resultsref->[$rnd]}[6] ) ;
      ${$resultsref->[$rnd]}[7] = ' ' if (not defined ${$resultsref->[$rnd]}[7] ) ;
      ${$resultsref->[$rnd]}[8] = ' ' if (not defined ${$resultsref->[$rnd]}[8] ) ;
			# ETF?
      ${$resultsref->[$rnd]}[9] = ' ' if (not defined ${$resultsref->[$rnd]}[9] ) ;
			# Round
      ${$resultsref->[$rnd]}[10] = ' ' if (not defined ${$resultsref->[$rnd]}[10] ) 
				or ${$resultsref->[$rnd]}[10] eq '';
			# OL?
      ${$resultsref->[$rnd]}[11] = ' ' if (not defined ${$resultsref->[$rnd]}[11] ) 
				or ${$resultsref->[$rnd]}[11] eq '';
			# 'top' from "events" table for convenience
			if (defined $event{'top'}) {
      	${$resultsref->[$rnd]}[12] = $event{'top'} ;
			}
			else {
      	${$resultsref->[$rnd]}[12] = '';
			}

			my $restOfLine = join ",", @{$resultsref->[$rnd]};
			print RESULTS "$restOfLine,\n";  # add null id field
		}
	}
	%json = (); # clear
}


sub parseAward {
	# For Inst Matchpoint, STaC, NAP & GNT events, gold, red silver and black
	# points are awarded.  Split the Award field(s) if there is a comma
	# and split again by space. Assign multiple awards to Award1/Color1
	# & Award2/Color2  Return up to 4 values.
	# Awardstring can look like:
	#"Awards":"1.00 Gold,1.63 R/B" 
	# or, alas
	# "Awards":""
	# or for teams,
	# "Nick Warden" :{"Award":"0.14 Gold,2.56 Blk","pnum":"2173700"}, more than one color award
	# "Cheryl Baker":{"Award":"5.00 (A)",          "pnum":"8696667"}	Blk Overall/Section award
	# "Roger Barker":{"Award":"0.52",              "pnum":"3997766"}, Blk match award
	# N.B. the unfortunate arrangement of arguments - value:key, value:key
	# Sigh.

	my ($awardstring) = @_ ;
	return ('','','','') if ! $awardstring ;
	my ( %sortedawards, @returnlist, %awardhash ) ; 

	my @awards = split /,/, $awardstring, 2 ; # max of 2 award pigments 
	foreach my $award ( @awards ) {
		($value, $key) = split / /, $award ; # hoping no stray white space WRONG!
		# awardhash keys might be the color, NOT the value, which might
		# not be unique!
		$key = 'Blk' if ! $key ; # for homestyle pairs and Swiss team match award, 
		#													 only value is present in the awardstring
		# case "Award":"5.00 (A)" $value = "5.00", $key="(A)"
		if ($key =~ /\(\w\)/) { # e.g. (A) or (C) ; check for STaC game
			$value .= " $key"; # put (A) back with 5.00
			$key = 'Silver'; # override later if STaC or sectional
		}
		$awardhash{$key} = $value ; 
	}
	foreach my $color (sort keys %awardhash) {
		push @returnlist, ( $color, $awardhash{$color} ) ;
	}

	return ( @returnlist ) ; # key1, value1, key2, value2
}
					
sub getpnum {
	my $nametocheck = $_[0];

	# firstname=1st word; lastname=the remainder - handles "Catherine" "Van Fleet"
	my ($firstname,$lastname)  = split /\s+/, $nametocheck, 2;
#	 if nametocheck has only 1 word, it must be the lastname
	if (not defined $lastname) {
		if (not defined $firstname) {
			return ""; # not sure how this happens, but don't search for ''!
		} else {
			$lastname = $firstname; 
			$firstname = '';
		}
	}
	if ($lastname =~ /Bernard/i) {
		if ($firstname eq 'Cheryl') { # help Sheryl
			$firstname  = 'Sheryl';
		}
	}
	if ($lastname =~ /VanFleet/i) {
		if ($firstname eq 'Catherine') { # help Catherine
			$lastname  = 'Van Fleet';
		}
	}
	if ($lastname =~ /Ann Deagen/i) {
		$firstname = 'Mary Anne'; # help Mary Anne
		$lastname  = 'Deagen';
	}
	if ($lastname =~ /Mueller-Warrant/i) {
		if ($firstname eq 'George') { # help George
			$lastname   = 'Muller';
			$firstname  = 'George Muller';
		}
	}
	if ($lastname =~ /Warrant/i) {
		if ($firstname eq 'Rhonda') { # help Rhonda
			$lastname  = 'Mueller-Warrant';
		}
	}
	if ($lastname =~ /Crutcher/i) {
		$firstname = 'Luarell'; # help Luarell
	}
	if ($lastname =~ /Findley/i) {
		$lastname = 'Findlay'; # help Victoria
	}
	if ($lastname =~ /Fridley/i) {
		$lastname = 'Findlay'; # help Victoria
	}
	if ($lastname =~ /Flame/i) {
		$lastname = 'Flamme'; # help Avery
	}
	if ($lastname =~ /Sheih/i) {
		$lastname = 'Hseih'; # help Avery
	}
	if ($lastname =~ /Funk/i) {
		$lastname = 'Frunk'; # help Edna
	}
	if ($lastname =~ /Mc Cuaig/i) {
		$firstname = 'Karen' ; # help Karen out
		$lastname = 'McCuaig' ; 
	}
	if ($firstname =~ /Ilene/i) {
		$firstname = 'Eileen' ; # help Eileen out
	}
	if ($lastname =~ /Moreno/i) {
		$firstname = 'Caitlin' ; # help Katie out
	}
	if ($lastname =~ /Vanova/i) {
		$lastname =~ s/Vanova/Vanover/ ; # help Debbie out
	}
	if ( ($firstname =~ /Paul/i) and ($lastname =~ /Adams/i) or
	     ($firstname =~ /T/)   and ($lastname =~ /Paul Adams/i) ) {
		$firstname = 'T Paul'; $lastname = 'Adams';
	} # T Paul is worth the effort

	# if it comes that, compare only truncated first names
	my $firstnm = substr $firstname, 0, 2 ;

	my $hit = 0; my $trunfirstnm = '' ;
	my (@matchedlist, @trfnmatchedlist);

# 				- reminder -
#	$pnum      = $sortedpnumname[$idx]->[0] ;
#	$firstname = $sortedpnumname[$idx]->[1] ;
#	$lastname  = $sortedpnumname[$idx]->[2] ;

	foreach my $listref ( @sortedpnumname ) {
		if (lc($lastname) eq lc($listref->[2]) ) {
			$hit++ ; # found a match; are there others? count hits
			push (@matchedlist, $listref); # save match, hope there's only 1
		} else {
			last if ($hit); # exit once we have a hit, followed by no hits (since we sorted the list by
											# last name we know there are no more hits possible.)
		}
	}

	# after finishing the lnm search loop, did we find any matches?
	
	if ($hit == 1) { # we found a last name match, yay. better confirm fn match too.
		$trunfirstnm = substr $matchedlist[0]->[1], 0, 2 ;
		if ( lc($firstnm) eq lc($trunfirstnm) ) {
			print "Inserted pnum $matchedlist[0]->[0] for ln matched $nametocheck\n";
			return $matchedlist[0]->[0] ; # return the pnum
		} else {
			print "No match for $nametocheck\n";
			return "";
		}

	} elsif ($hit > 1) { # drat, more than one last name matched.  now compare first names
		my $fnhit = 0 ;
		foreach my $listref ( @matchedlist ) {
			$trunfirstnm = substr $listref->[1], 0, 2 ;

			if ( lc($firstnm) eq lc($trunfirstnm) ) {
				$fnhit++ ; # found a truncated first name match; are there others? count fnhits
				push (@trfnmatchedlist, $listref); # save this list (full first name), hope there's only 1 match
			} else {
				last if ($fnhit); # exit fn search once we have a fnhit, followed by no fnhits (since we also sorted 
													# the list by first name we know there are no more fnhits possible.)
			}
		}

	# after finishing the fnm search loop, did we find any matches?

		if ($fnhit == 1) { # we found a unique firstnm match, yay.
			print "Inserted pnum $trfnmatchedlist[0]->[0] for fn matched $nametocheck\n";
			return $trfnmatchedlist[0]->[0]; # return the pnum

		} elsif ($fnhit > 1) { # Hmm, now what?? more than one match found
			# debug 
			print "Multiple potential $lastname matches found for $nametocheck:\n";
			foreach my $listref ( @trfnmatchedlist ) {
		 		print "\t$listref->[0] $listref->[1]\n";
			}
			print "No pnum inserted\n";
			return "";
		}
	} else { # hit == 0 - no last name match found
		# debug 
		print "No match for $nametocheck\n";
		return "";
	}
}

sub bylastname {

#my $listrefa = $a;
#my $listrefb = $b;
#	$pnuma  = $a->[0] ;
#	$firsta = $a->[1] ;
#	$lasta  = $a->[2] ;

#	$pnumb  = $b->[0] ;
#	$firstb = $b->[1] ;
#	$lastb  = $b->[2] ;

			# compare last name first
		$a->[2] cmp $b->[2]
		       	||
		$a->[1] cmp $b->[1];
			# compare first name second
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

	($cluba, $GameIda ) = $a =~ /\w:.*\\(\w*results).*(\d{6}\w{1,3})\.json/i ;
	($clubb, $GameIdb ) = $b =~ /\w:.*\\(\w*results).*(\d{6}\w{1,3})\.json/i ;

	$GameIda cmp $GameIdb
						||
	$cluba cmp $clubb ;
}

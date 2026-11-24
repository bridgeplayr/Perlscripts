#!/usr/bin/perl -w
#
# !!!!!!!!!!!!!!!!!!!!!!!!!! IMPORTANT WARNING !!!!!!!!!!!!!!!!!!!!!!!!!!!!!#
#
# Note - ACBLmerge.pl version 2.10RWG or higher, plus ACBLmergePairs10.js 
# MUST BE USED at the club in order for the added field "ole" to be found
# and inserted into the 'results' table.  Otherwise, 'round' will be lost. 
# If the club hasn't migrated, you'll have to copy the club results to
# /regression hierarchy, and rerun ACBLmerge, and create a new json file,
# which you can then feed to this script, and/or JSONtoCSV.pl  
#
# !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!#

# Open the JSON file(s) specified in ARG[0], extract the data req'd for the 4
# tables of the db, and update the db with data from each event: Events,
# Players, HandsDDS, Results.  Just like JSONtoCSV.pl, this program appends
# the data to the 4 dbTable files in $csvhome, plus this program sends the
# records directly to the db.

# JSON files include 3 top level hashes: event, players, & boards (hands) plus
# unused top level hashes: 'creator', 'version'
#
# version 1.8 11/22/2026  Added ftp credentials' retrieval from config.pl instead of
# 	embedding them.  This allows this script to be safely added to my PS repo.
# 	Modified DBI->connect to add ', mysql_ssl  => 1' to the option hash.
# 
# version 1.7 9/2/2026 Added Diag msgs
#
# version 1.6 8/07/26 Changed handling of $opt_t table specific updates.  I 
# 	forgot that the arg expected a single char: "e", or "p", etc.  I wanted
# 	only to update the players table, so I entered -t players.  This matched
# 	both /e/ as well as /p/.  Doh!  Changed the match to /^e/ and /^p/ etc.
#
# version 1.5 6/12/26 Added OLE to table 'results' between 'OL' and 'top'.

# version 1.4 1/13/26 Changed DB schema Rnk123S->RnkABC_Sc and 
# 	Rnk123O->RnkABC_Ov.  Changed the $dbh->prepare( statements.  Did NOT
# 	change the associative array names in the JSON file, because that would
# 	have required a change to ACBLmerge.  Sheesh.  Completely unnecessary.
# 	N.B the JSON data descriptors now mismatch the DB fields.
#
# version 1.3 3/5/24 uppercased GameId
#
# version 1.2 12/30/23 Modified 'movement' key to include "/" char for NewDeal
# 	Barometer movements - Barometer/Mitchell or Barometer/One Winner.  In the
# 	DB unfortunately, the fieldwidth allows only one char beyond the '/' but
# 	that's enough to distinguish between the two.  Tried to add recovery from
# 	disconnecting from the db.  Not sure it's working.
#
# version 1.1 12/07/22 Added abililty to process multiple json files
#
# version 1.0 Initial release 11/11/22

use Getopt::Std;

use DBI;
use JSON::PP qw(decode_json) ;
my $EXIT_SUCCESS          =   0;
my $version = "1.8" ;

(my $bname = $0) =~ s/.*[\\\/]//;

if ( scalar(@ARGV) == 0 ) {
  
  warn "\n  Missing parameter(s)\n";
  
  warn << "DONE";

  Usage: $bname -t -d <table> jsonfile(s)

  jsonfile  : JSON file produced by ACBLmerge
    
  Parses each JSON file, and creates a table entry for the associated 
  ACBLscore'd game.  Uploads the table entries to the DB hosted by Siteground
  and displayed by 
		https://www.acbridge.org/Unit477AssessmentApp/index.php

	Option -t limits the update to a specific table: 
						e=events; p=players; h=handsdd-and-results (inseparable)

				 -d <num>	Debug level 0:2


	Version $version
DONE

  exit($EXIT_SUCCESS);
}

our %opts;

# -t <table> specifies the table(s) to update; else all tables
# -t e for events, p for players, h for handsdd & results (inseparable), 
# or -t ep for events and players
getopts("t:d:"); 

# getopts("pf:"); # if '-p' arg is entered, $opt_p is true, else false, and
#                      '-f' expects a following argument, 
#                      			so $opt_f = value following '-f'

our $DIAG = $opts{d} // 2; # default

my $files = join ' ',@ARGV;
@jsonfiles = glob("$files");

# expected to run from the C:\ACBLSCOR\GAMEFILE folder
# chdir $jsonhome or die "Can't cd to $jsonhome: $!\n";

my $csvhome  =
"H:\\Documents\\bridge\\BridgeDB\\csv\\new";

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

# table %boards fields #############################################################
# for each board, add fields 'GameId' and 'club' to each row, even though 
# they are not in the JSON hash.  Add the following keys to the resultsfields in the 
# top-level 'boards' hash in the board loop.  
my @HandsDDFields = ( 'GameId', 'club', 'board_id', 'deal', 'gibdd', 'parNS', 'parEW', 
	'totalTrumps', 'totalTricks', 'parContract0', 'parContract1', 'parContract2', 'id' );
# N.B. 'deal' field: String usually begins with "W:"; fields separated by "."

# table results: fields added: key/values to %boards to match the fields in the table
# ########################## added 'top' from events ###################################
my @resultsFields = ('nsscore', 'nsmtchpts', 'ewmtchpts', 
	'nspair', 'npnum', 'spnum',      'ewpair', 'epnum', 'wpnum',
	'contractLevel', 'ContractDenom', 'Declarer', 'ContractResult', 
	'ETF', 'round', 'OL', 'OLE', 'top', 'id' ) ;
#	'ETF', 'round', 'OL', 'top', 'id' ) ;

# %event keys [hasPct, lastmod, isMultiSession, hasOverallRanks, finalAwards not used]
# add 'GameId' field to the table for each section, even though not in the hash.
# N.B. must break out the @%event{'sections'} array into individual sections in a loop
# #############################################################
my @eventFields = ( 'GameId', 'club', 'datestr', 'event', 'scoring', 'session', 'gametype', 'rating', 
	'section', 'movement', 'rounds', 'director', 'nstrats', 'strats', 'max_mp1', 'max_mp2', 'max_mp3', 
	'top', 'clubnum', 'sanction', 'id' ) ; 

# my $header ; nope; not after you've established the table structure

open (EVENTS,  ">>$csvhome\\events.csv")  or die "events.csv: $!\n";

open (PLAYERS, ">>$csvhome\\players.csv")   or die "players.csv: $!\n";

open (HANDSDD, ">>$csvhome\\handsdd.csv") or die "handsdd.csv: $!\n";

open (RESULTS, ">>$csvhome\\results.csv") or die "results.csv: $!\n";

# Use this A of lists to find pnums for players with assigned pnum
# open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\namenumCityStCountry.csv") or die "namenumCityStCountry.csv: $!\n";
# Try this much bigger file with many more entries of players with no pnums
# open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFOROSE.csv") or die "PLINFO.csv: $!\n";
# open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFO.csv") or die "PLINFO.csv: $!\n";
open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFOaddnums.csv") or 
		die "PLINFOaddnums.csv: $!\n";
my @pnumname; 
while (<PL>) {
# my ($n,$f,$l) = split ',', $_, 4; # num, first, last - discard 'city', 'state' & 'country'
	my ($l,$f,$n) = split ',', $_, 4; # last , first, num - discard STREET1, STREET1, CITY, STATE, TOT_POINTS
	push (@pnumname, [$n,$f,$l] ); # the list is an anonymous array
}

# pre-sort the file PLINFOaddnames.csv, so not necessary to sort below
# my @sortedpnumname = sort bylastname @pnumname;
my @sortedpnumname = @pnumname;
my $awardstring ;
my %AwardHash ;
# top level hash keys: 'pairs', 'boards', 'event', 'version', 'creator', ...
my (%event, $creator, %pairs, %boards, %teams, %players) ;

foreach my $jf (@jsonfiles) {
	my $GameID ;
	($GameId) = $jf =~ /.*(\d{6}\w{2,})\.json$/i ;
	$GameId =~ tr/a-z/A-Z/; # force uppercase in case you were lazy with gAmEId

	# print STDERR "json file = $jf\n";
	# next;

	if ( $GameId !~ /\d{6}\w{2,}/ ) {
		warn "GameId $GameId\.json filename not formatted correctly: NNNNNN[MAE][Sctn] - exiting\n";
		exit; 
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
	# next if not exists $json{'event'} ; # corrupt json file?
	if ( not exists $json{'event'} ) { # corrupt json file?
		warn "Corrupt json file\n";
		exit ;
	}

	my $isIndy = 0;
	my $isMitchell = 0;
	my $isOneWinner = 0;
	my $isHomeStyle = 0;


	# PAIRS, INDY
	%event  = %{$json{'event'}};
	$creator= $json{'creator'} if defined $json{'creator'};
	%pairs  = %{$json{'pairs'}} if defined $json{'pairs'};
	%boards = %{$json{'boards'}} if defined $json{'boards'};
	# TEAMS
	%teams  = %{$json{'teams'}} if defined $json{'teams'};
	%players= %{$json{'players'}} if defined $json{'players'};

	if (defined $event{'movement'} ) { #trim off \r
		($event{'movement'}) = $event{'movement'} =~ /([\w\-\/ ]+)/ 
	} else { 
		$event{'movement'} = '';
	}
	if ($event{'gametype'} !~ /teams/) { # take care of teams' 'movement' below in TEAMS section
		# sure hope it's BAM, indy or pairs - MITCHELL or ONE WINNER; examine first pair for 'N'
		foreach my $pair (sort byId keys %pairs ) {
			$isMitchell = $pair =~ /[NE]/; # if pair has N or E, this is a Mitchell movement
			last; # only need to look at the first pair id, thanks
		}
		if (not $isMitchell ) {
			$isOneWinner++;
		}
	}

	if ($event{'gametype'} eq 'teams') { # could be VICTORY POINTS or WIN/LOSS
		$event{'scoring'} = $event{'gameformat'} ;
	} else {
		$event{'scoring'} = 'Matchpoints'; # there are lots of other possibilities too
	}
	
	$event{'GameId'}  = $GameId ; 
	
	# Misc cleanup stuff for the event table for each section - except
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
		$isCAR = -1 + @{$event{'sections'}}; # isCAR=0 if only 1 section; =1 if >1 section
	} else {
		# HomeStyle pairs have this deficiency -  no $event{'sections'}
		# array
		$sectionlistref->[0] = 'A' ; # how hard can this be?
	}

	# a small number of the json indy games decode the strats
	# incorrectly: 'nstrats'>50 and 'strats'="A[BC],---,--- ... --," 
	# fix that here
	if ( $event{'gametype'} eq 'indy' ) {
		$isIndy = 1;
		$event{'strats'} =~ s/^(\w{1,3}),.*/$1/; # keep only the first 1-3 characters 
	} else {
		$isIndy = 0;
	}

	# fix the lack of strats in team games
	if ( $event{'gametype'} eq 'teams' ) {
		$event{'nstrats'} = scalar @{$mplimitsref} ; # num strats = # mplimits
	}
	my $section ; 

#################################################################################
############################   EVENTS table #####################################
# movement undefined for team game - insert either Homestyle Pairs              #
# or Swiss Teams, depending on the number of the number of players on the team  #
#################################################################################

	# when movement undefined for team game, insert either Homestyle Pairs
	# or Swiss Teams, depending on the number of the number of players on the team
	if ( $event{'gametype'} eq 'teams' ) {
		my @listofteams = keys %teams;
		my $firstTeamIcomeTo = $listofteams[0]; #teams do not always start at 1
		if (scalar @{$teams{$firstTeamIcomeTo}{'players'}}  > 2 ) {
			$event{'movement'} = "Swiss teams"; 
		} else {
			$event{'movement'} = "HomeStyle Pairs";
			$isHomeStyle = 1;
		}
	} elsif ($event{'movement'} =~ /MITCHELL/i ) {
			$isMitchell = 1;
	} elsif ($event{'movement'} =~ /ONE WINNER/i ) {
			$isOneWinner = 1 ;
	} elsif ($event{'movement'} =~ /Barometer/i ) {
			# TCG games on BBO are always Barometer movement, so to determine
			# whether there is an EW section (Mitchell-like), examine the %pairs
			# hash to see if any pair has 'E'.  If yes, isMitchell=1, else
			# isHowell=1
			my @pairlist = sort keys %pairs ;
			foreach my $pair (@pairlist) {
				if ( $pair =~ /E/ ) {
			    $isMitchell = 1;
					last;
	     }
	    }
			if (!$isMitchell) { $isOneWinner = 1 ; } # if Barometer & not Mitchell,
			                                         # must be Howell
	}

	# $event{'rating'} =~ s/,//g; # remove any stoopid commas


	################################################################################
	########## Time to get down to business - open a channel to the db #############
	#                                                                              #
	# get credentials from $ps/config.pl

	die "Environment variable ps is not set\n"
    unless defined $ENV{ps} && length $ENV{ps};

	my $config_file = "$ENV{ps}/config.pl";

	my $config = do $config_file;

	die "Could not read $config_file: $@" if $@;
	die "Could not read $config_file: $!" unless defined $config;

	my $dbname 	= $config->{db_name};
	my $dbhost 	= $config->{db_host};
	my $dbuname = $config->{db_user};
	my $dbpwd 	= $config->{db_pass};
	my $dbh =
	DBI->connect(
		"dbi:mysql:database=$dbname;host=$dbhost:3306", 
		$dbuname, $dbpwd, 
		{AutoCommit=>1, RaiseError=>1, PrintError=>0, mysql_ssl  => 1}
		) or die "Can't conect to db: $DBI::errstr";

	my ($sth, $sth_HANDS, $sth_RESULTS );
	#                                                                              #
	################################################################################

	if (! $opt_t or $opt_t =~ /^e/i ) {
		$sth = $dbh->prepare( q{
			INSERT INTO events
			( GameId, 	club, 		datestr, event, 	scoring, session, 
				gametype, rating, 	section, movement, rounds, 
				director, nstrats, strats,   max_mp1, 	max_mp2, 
				max_mp3, 	top, 			clubnum, sanction) 
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		}) or die $dbh->errstr;
	# print   "\n\tPreparing to add to the 'events' table\n";
		diag(1, "\n\tPreparing to add to the 'events' table\n");

		# each json file contains only 1 section except for CAR games with 2
		# sections combined.  In that case, a CAR game will be listed twice.  So
		# don't loop thru the $sectionlist
		$event{'section'} = $sectionlistref->[0]; # add this key
		$section = $event{'section'}; # will come in handy later

		# for json files created by ACBLmerge, %events{'rounds'} is not filled.
		# Fill it if we have results from the %boards hash
		if (not defined $event{'rounds'} and defined $json{'boards'} ) {
			$event{'rounds'} = 0 ; # must create this hash!
			# For those files, do this:
			# from RESULTS section, count the unique pairings of a couple pairs in each dir,
			# if Mitchell.  If Howell, must check pairid in both dirs.
			foreach my $bdnum (sort numerically keys %boards ) {
				my $resultsref = $boards{$bdnum}{'results'}; # array ref
				my $rounds = scalar @{$resultsref} ; # number of results per board
				$event{'rounds'} = $rounds if $rounds > $event{'rounds'};
			}
		}

		foreach my $field (@eventFields) {
			$event{$field} = "" if not exists $event{$field} ;
			$event{$field} =~ s/,/ /g; # remove stoopid commas
			if ($event{'club'} eq 196253 ) {
				$event{'club'}  = "Albany Duplicate Bridge C" ; # almost always right except ...
			}
			if ($event{'club'} eq "" or $event{'club'} eq 138248 ) { # sheesh
				$event{'club'}  = "Corvallis Duplicate Bridg" ; # almost always right except ...
				$event{'club'}  = "Albany Duplicate Bridge C" if $event{'GameId'} eq '210909AA';
			}
			$event{'club'} =~ s/Albany Corvallis Bridge C/Corvallis Duplicate Bridg/ ;
			$event{'event'} =~ s///g; # stray character crept in 06/19
			print EVENTS $field eq 'id' ? "$event{$field}" : "$event{$field}," ;
		} # foreach field
		print EVENTS "\n";

		if (!$dbh) {
			DBI->connect(
				"dbi:mysql:database=$dbname;host=$dbhost:3306", 
				$dbuname, $dbpwd,
				{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
				) or die "Can't conect to db: $DBI::errstr";
		}
		$sth->execute(
		$event{'GameId'},   $event{'club'}, 	$event{'datestr'}, $event{'event'},
		$event{'scoring'},  $event{'session'}, 
		$event{'gametype'}, $event{'rating'}, $event{'section'}, $event{'movement'}, 	$event{'rounds'}, 
		$event{'director'}, $event{'nstrats'},$event{'strats'},  $event{'max_mp1'}, 	$event{'max_mp2'}, 
		$event{'max_mp3'},  $event{'top'}, 		$event{'clubnum'}, $event{'sanction'} 
		) or die $dbh->errstr;
		# print "\tFinished adding $event{'club'} $GameId game to the 'events' table\n";
		diag(1, "\tFinished adding $event{'club'} $GameId game to the 'events' table\n");
	}

	#################################################################################
	#############################   PLAYERS table - pairs  ##########################
	#
	# PAIR GAMES, including INDY GAMES, but NOT HomeStyle Pairs, which is a team game
	#
	#################################################################################

	if (! $opt_t or $opt_t =~ /^p/i ) {
		if (!$dbh) {
			DBI->connect(
				"dbi:mysql:database=$dbname;host=$dbhost:3306", 
				$dbuname, $dbpwd,
				{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
				) or die "Can't conect to db: $DBI::errstr";
		}
		$sth = $dbh->prepare( q{
			INSERT INTO players
			( GameId,  club,  player_pair_team, player1, pnum1, player2, pnum2, player3, 
				pnum3, player4, pnum4, 						player5, pnum5, player6, pnum6, Flt, 		
				Pct, 		Score, 	Award1,	 					Color1, Award2, Color2,  Reason, 
				RnkA_Sc,RnkB_Sc,RnkC_Sc, 					RnkA_Ov,RnkB_Ov,RnkC_Ov, Adjust)
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 
								?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		}) or die $dbh->errstr;
	# print   "\n\tPreparing to add to the pairs 'players' table\n";
		diag(1, "\n\tPreparing to add to the pairs 'players' table\n");

		foreach my $pair (sort byId keys %pairs ) {

			# add these fields to players table
			$pairs{$pair}{'player_pair_team'} = $pair ;
			$pairs{$pair}{'club'}             = $event{'club'} ;
			$pairs{$pair}{'GameId'}           = $GameId ; 
		
			# json field "Awards" includes the pigment of the award
			$awardstring = $pairs{$pair}{'Awards'};
			if ($awardstring) {

				($pairs{$pair}{'Color1'}, $pairs{$pair}{'Award1'} ,
				 $pairs{$pair}{'Color2'}, $pairs{$pair}{'Award2'} ) = parseAward ($awardstring) ;
			 # print "awardstring $awardstring color1=$pairs{$pair}{'Color1'}, Award1=$pairs{$pair}{'Award1'}, Color2=$pairs{$pair}{'Color2'}, Award2=$pairs{$pair}{'Award2'}\n";

			# Odd details
				$pairs{$pair}{'Color1'} = "Silver" if ($event{'rating'} =~ /stac/i) or
																							($event{'rating'} =~ /sectional/i) ;
			} else { # no award, then no Color or Reason
					$pairs{$pair}{'Color1'} = '' ;
					$pairs{$pair}{'Color2'} = '' ;
					$pairs{$pair}{'Reason'} = '' ;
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
				$pairs{$pair}{$field}='' if not defined $pairs{$pair}{$field} ;
				$pairs{$pair}{$field} =~ s/,//g; # remove any commas
				if (not defined $pairs{$pair}{'pnum1'} ) {$pairs{$pair}{'pnum1'} = ''};
				if (not defined $pairs{$pair}{'pnum2'} ) {$pairs{$pair}{'pnum2'} = ''};
				if (not defined $pairs{$pair}{'pnum3'} ) {$pairs{$pair}{'pnum3'} = ''};
				if (not defined $pairs{$pair}{'pnum4'} ) {$pairs{$pair}{'pnum4'} = ''};
				if ( ($field eq 'pnum1') or ($field eq 'pnum2') or ($field eq 'pnum3') or ($field eq 'pnum4')) {
					if ($pairs{$pair}{'pnum1'} eq '') { # if blank, supply a pnum for player1
						$pairs{$pair}{'pnum1'} = getpnum($pairs{$pair}{'player1'}) ;
					}
					if (defined $pairs{$pair}{'player2'} and not $isIndy) { # indy games have no player2s!
						if ($pairs{$pair}{'pnum2'} eq '') { # if blank, supply a pnum for player2 unless Indy
							$pairs{$pair}{'pnum2'} = getpnum($pairs{$pair}{'player2'}) ;
						}
					}
					# how can a pair have 'player3' and 'player4' ? BAM!
					if (defined $pairs{$pair}{'player3'} ) {
						if ($pairs{$pair}{'pnum3'} eq '' and $pairs{$pair}{'player3'}) { # if player3 supply a pnum 
							$pairs{$pair}{'pnum3'} = getpnum($pairs{$pair}{'player3'}) ;
						}
					}
					if (defined $pairs{$pair}{'player4'} ) {
						if ($pairs{$pair}{'pnum4'} eq '' and $pairs{$pair}{'player4'}) { # if player4 supply a pnum 
							$pairs{$pair}{'pnum4'} = getpnum($pairs{$pair}{'player4'}) ;
						}
					}
				}
				print PLAYERS $field eq 'id' ? "$pairs{$pair}{$field}" : "$pairs{$pair}{$field},";
			} # foreach field
			print PLAYERS "\n";

			if (!$dbh) {
				DBI->connect(
					"dbi:mysql:database=$dbname;host=$dbhost:3306", 
					$dbuname, $dbpwd, 
					{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
					) or die "Can't conect to db: $DBI::errstr";
			}
			$sth->execute(
				$pairs{$pair}{'GameId'}, $pairs{$pair}{'club'}, $pairs{$pair}{'player_pair_team'},
				$pairs{$pair}{'player1'}, 
				$pairs{$pair}{'pnum1'},  $pairs{$pair}{'player2'}, $pairs{$pair}{'pnum2'}, $pairs{$pair}{'player3'}, 
				$pairs{$pair}{'pnum3'},  $pairs{$pair}{'player4'}, $pairs{$pair}{'pnum4'}, $pairs{$pair}{'player5'}, 
				$pairs{$pair}{'pnum5'},  $pairs{$pair}{'player6'}, $pairs{$pair}{'pnum6'}, $pairs{$pair}{'Flt'}, 
				$pairs{$pair}{'Pct'}, 	 $pairs{$pair}{'Score'},  $pairs{$pair}{'Award1'}, $pairs{$pair}{'Color1'}, 
				$pairs{$pair}{'Award2'}, $pairs{$pair}{'Color2'}, $pairs{$pair}{'Reason'}, 
				$pairs{$pair}{'Rnk1S'},  $pairs{$pair}{'Rnk2S'}, $pairs{$pair}{'Rnk3S'}, 
				$pairs{$pair}{'Rnk1O'},  $pairs{$pair}{'Rnk2O'}, $pairs{$pair}{'Rnk3O'}, $pairs{$pair}{'Adjust'}
			) or die $dbh->errstr;
			# print "\t\tadding pair $pair to the 'players' table\n");
			diag(2, "\t\tadding pair $pair to the 'players' table\n");
		} # foreach pair
		# print "\tFinished adding to the pairs 'players' table\n";
		diag(1, "\tFinished adding to the pairs 'players' table\n");
		

	################################################################################
	#
	############################   PLAYERS table - teams  ##########################
	#
	################################################################################

		# TEAM GAMES, including HomeStyle Pairs

		if (!$dbh) {
			DBI->connect(
				"dbi:mysql:database=$dbname;host=$dbhost:3306", 
				$dbuname, $dbpwd, 
				{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
				) or die "Can't conect to db: $DBI::errstr";
		}
		$sth = $dbh->prepare( q{
			INSERT INTO players
			( GameId,  club,  player_pair_team, player1, pnum1, player2, pnum2, player3, 
				pnum3, player4, pnum4, 						player5, pnum5, player6, pnum6, Flt, 		
				Pct, 		Score, 	Award1,	 					Color1, Award2, Color2,  Reason, 
				RnkA_Sc,RnkB_Sc,RnkC_Sc, 					RnkA_Ov,RnkB_Ov,RnkC_Ov, Adjust)
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 
								?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
		}) or die $dbh->errstr;
	# print "\n\tPreparing to add to the teams 'players' table\n" if %teams;
		diag(1, "\n\tPreparing to add to the teams 'players' table\n") if %teams;

		# For certain games, mulitple color awards are possible, and depending
		# on which rounds each player played in, the award may vary by team
		# player.  Yuck.  Split the Award field for a comma and then split
		# again by space if found.  Assign awards per team as if all players
		# received the same award, put also assign awards per player to the
		# %teams{$team}{$plyr} hash: 'Award1'/'Color1' & 'Award2'/'Color2'.
		#
		# Teams had no 'Flt', 'pct', 'Score', Rank or Reason
		# keys, due to a deficiency in ACBLgamedecode.pm.  Depending on how
		# much ambition I can muster, I may address this issue.  
		#
		# Well, I DID add some of those fields for teams which was a chore.  But I 
		# botched the rank - pairs have both section and overall ranks of Rnk1S,Rnk2S,Rnk3S
		# and Rnk1O,2O,3O.  
		#
		# When I implemented ranking for teams I called them 
		# RnkO1, RnkO2 and Rnk03.  Well, the intent is clear ...  Now let's stuff
		# team results with those missing values.
		# ...now we can use player_Fields instead of team_Fields.
		#
		# Ok ok ok.  I fixed this too in ACBLmergeRWG2.5
		#
		# When done with all players on the team, compare their awards.  If, in any
		# team, one player's award is different from another player's award,
		# write a separate record for each player on the team.  Otherwise,
		# one record/team will be ok.  More yuck.
		#
		
		# Maximum muliple confusing identical hash names' warning!!!
		# Team json files have these hashes and subhashes:
		#
		# %event
		# 	keys: 'director', 'gametype', ... 'strats', 'gameformat'
		#
		# %teams 
		# 	keys: '1','2','3','4' ... (each team is a hash)
		# 		team keys: 'Flt','Score','Wins','Rnk10',..., 'players'=[list of player names]
		#
		# %players huh? yep, same name and content as the array 'players' inside the
		#               %teams{$teamnum}{'players'}
		# 	keys: "player name" (a hash)
		# 				keys: "Award", "pnum"
		#
		# %matches (empty unless Victory Point scoring)

		unless ( $event{'gametype'} =~ /BAM/i ) { # not made for a BAM game despite 
																							# the existence of a %team hash
		foreach my $team (sort byId keys %teams) {

			# add these non-JSON keys to each team's DB row
			$teams{$team}{'player_pair_team'}= $team ; 
			$teams{$team}{'club'}						 = $event{'club'} ;
			$teams{$team}{'GameId'}          = $GameId ; 

			# HomeStyle Pairs games require special treatment.  Calculate Pct and 
			# change 'score' to reflect Wins, even if VICTORY POINT scoring, since the
			# award is always based on Wins, not VP score.  
			# Also, ACBLscore never assigns overall Rnk to HS pairs.
			# Yuck.  So change 'score' to Wins, and assign RnknO.  (Teams always assign
			# only overall rank, never section.  Go figger.)

			if ( $event{'movement'} =~ /HomeStyle Pairs/i ) {
				my ($HSscore, @scorelist); # needed later for HS ranking

				$event{'rounds'} = 3; # some early versions of ACBLmerge.pl didn't assign a value
				# make list @scorelist of the 4 scores for later Rnk assignment
				foreach my $team (keys %teams) {
					# replace VP 'Score' with 'Wins' since that is what counts for
					# determining Rnk & award (which is entirely match award), then
					# recalculate 'Pct'.
					if ( $event{'scoring'} =~ /VICTORY/i ) {
						$teams{$team}{'Score'} = $teams{$team}{'Wins'} ; 
					}
					$teams{$team}{'Score'} = 0 if not exists $teams{$team}{'Score'};
					push @scorelist, $teams{$team}{'Score'};
				}
				$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / 3);

				@scorelist = sort numerically @scorelist; # sort ascending
				# print "$GameId - sorted ascending? scores: ",join ',',@scorelist,"\n";
				
				# Assigning Rnk requires examining the #wins.  Thankfully, 3 wins among
				# 4 pairs produces a countably small # of outcomes.
				#       Wins              Rnk
				# 3    1   1   1     1  2/4 2/4 2/4
				# 3    2   1   0     1   2   3   4
				# 2    2   2   0    1/3 1/3 1/3  4
				# 2    2   1   1     impossible combination
				# 2.5 1.5  1   1     1   2  3/4 3/4 (1 tie)
				# 2.5 1.5 1.5 0.5    1  2/3 2/3  4  (2 ties)
				# 1.5 1.5 1.5 1.5   1/4 1/4 1/4 1/4 (3 ties)

				my $wins = 0; 
				my $ties = 0;
				my $nscores = 4;

				$HSscore = $teams{$team}{'Score'} ; 
				foreach my $score (@scorelist) {
					if ($HSscore > $score) {
						$wins++;
					} elsif ($HSscore == $score) {
						$ties++;
					} elsif ($HSscore < $score) {
						last; # we're done because the rest of the scores are greater than my score
					}
				}
				# If you tie only once, the tie is with your own score.  If you 
				# tie with more than 1 other score, construct a tie for ith/jth positions.

				foreach my $team (keys %teams) {
					if ($ties>1) {
						$lower_rank  = $nscores-$wins-$ties+1;
						$upper_rank  = $nscores-$wins;
						$teams{$team}{'Rnk1O'} = "$lower_rank" . "/" . "$upper_rank" ; # 2/3 or 2/4
					} elsif ($ties==1) { # one tie - your own score
						$teams{$team}{'Rnk1O'} = $nscores-$wins;
					} else { # no ties, no wins - should never happen!
						$teams{$team}{'Rnk1O'} ='?';
					}
				}
			} # if Homestyle Pairs
				
			# We can now fill in Pct for nonHS teams since I added 'rounds' to the event 
			# hash for team games, for Victory Point team games, anyway.  Since we
			# always play 20VP scoring, the possible score = 20 * $rounds.  So now we can 
			# calculate Pct for VICTORY POINT games.  For WIN-LOSS, knowing the # rounds also
			# allows Pct to be calculated.
			# "scoring" is the hash key where I decided to stuff either "WIN-LOSS" or "VICTORY POINT" for the
			# chosen scoring method.  Sheesh.
			if ( $event{'rounds'} =~ /\d+/ and ($event{'movement'} !~ /homestyle/i) ) {
				if ( $event{'scoring'} =~ /WIN-LOSS/ ) {
					$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / ($event{'rounds'}));
				}
				if ( $event{'scoring'} =~ /VICTORY/ ) {
					$teams{$team}{'Pct'} = sprintf "%5.2f", 100*($teams{$team}{'Score'} / (20*$event{'rounds'}));
				}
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
			# 'players' is a hash key of '%teams' containing a list (array) of players; 
			# 2 names if HomeStyle Pairs, more for Swiss team format or KOs
				my $pname = $teams{$team}{'players'}->[$indx-1] ;
				my $playerkey = 'player' . $indx ; # 'player1', 'player2', etc
				my $pnumkey = 'pnum' . $indx ; # 'pnum1', 'pnum2', etc
				$teams{$team}{$playerkey} = $pname ; # add key 'playerx'=name
				$teams{$team}{$pnumkey}   = $players{$pname}{'pnum'} ; # add key 'pnumx'=pnum

				if (not defined $players{$pname}{'pnum'} ) {$players{$pname}{'pnum'} = ''};
				if ($players{$pname}{'pnum'} eq '' ) { # if blank, supply a pnum for dis player
					$teams{$team}{$pnumkey} = getpnum($pname) ; # don't have to worry
					# about counting players for HomestylePairs, since the 'teams' 'players' hash is an array
					# containing only as many members as are on the team.  Whew!
				}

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
					$teams{$team}{'Reason'}         = 'O' . $1; # assume Overall
				}

				if ($awardstring) {

					($teams{$team}{'Color1'}, $teams{$team}{'Award1'}, 
					 $teams{$team}{'Color2'}, $teams{$team}{'Award2'}) =  parseAward ($awardstring) ;

				# Odd details - impossible: STaC is only a pairs game.
					$teams{$team}{'Color1'} = "Silver" if ($event{'rating'} =~ /stac/i) or
																								($event{'rating'} =~ /sectional/i) ;

					($teams{$team}{$pname}{'Color1'}, $teams{$team}{$pname}{'Award1'}, 
					 $teams{$team}{$pname}{'Color2'}, $teams{$team}{$pname}{'Award2'}) =  parseAward ($awardstring) ;

					# add each player award to the team hash; if each player has unique award, 
					# record player award, otherwise, just use the (repeated) player award

					$teams{$team}{$pname}{'Color1'}='Silver' if ($event{'rating'} =~ /stac/i) or 
																											($event{'rating'} =~ /sectional/i) ;
				} else { # no award, then no Color or Reason
					$teams{$team}{'Color1'} = '' ;
					$teams{$team}{'Color2'} = '' ;
					$teams{$team}{'Reason'} = '' ;
					$teams{$team}{$pname}{'Color1'} = '' ;
					$teams{$team}{$pname}{'Color2'} = '' ;
					$teams{$team}{$pname}{'Reason'} = '' ;
				}

				# Decision time: How many DB rows to create for this team?  If each
				# team member received the same award, there is no need to have a
				# separate entry for each member of the team.  But if each player on
				# the team had a different award, then each team member must have
				# his/her own entry in the table.  Has never happened at the club.

				foreach my $plyr ( @{$teams{$team}{'players'}} ) {
					next if ! exists $players{$plyr}{'Award'} ;
					my $plyraward = $players{$plyr}{'Award'} ;
					$AwardHash{$team}{$plyraward} = $plyr ;
				}
			} # indx loop of players on the team

			# if each player on the team has same award, then there will be only one 
			# unique key in the %AwardHash, so we'll find only one DB record per team.  
			# Reminder:
			# my @player_Fields  = ( 
			# 'GameId', 'club', 'player_pair_team', 
			# 'player1', 'pnum1', 'player2', 'pnum2', 
			# 'player3', 'pnum3', 'player4', 'pnum4',
			# 'player5', 'pnum5', 'player6', 'pnum6',
			# 'Flt', 'Pct', 'Score', 
			# 'Award1', 'Color1', 'Award2', 'Color2', 'Reason', 
			# 'Rnk1S', 'Rnk2S', 'Rnk3S', 
			# 'Rnk1O', 'Rnk2O', 'Rnk3O', 'Adjust', 'id'

			my @nAward = keys %AwardHash ;
			# if (scalar @nAward == 1 ) { # all players have the same award - Whew!
					# now stuff each field in db table 'players'
					# warn "all players on team get same award\n";
			foreach my $field (@player_Fields) {
				$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
				$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
				print PLAYERS $field eq 'id' ? "$teams{$team}{$field}" : "$teams{$team}{$field},";
			}
			print PLAYERS "\n";

			# N.B. the reversed RnkS1 vs. Rnk1S in the db players table!!
			# $sth->execute(
			# 	$teams{$team}{'GameId'}, $teams{$team}{'club'}, $teams{$team}{'player_pair_team'},
			# 	$teams{$team}{'player1'}, $teams{$team}{'pnum1'}, $teams{$team}{'player2'}, $teams{$team}{'pnum2'}, 
			# 	$teams{$team}{'player3'}, $teams{$team}{'pnum3'}, $teams{$team}{'player4'}, $teams{$team}{'pnum4'}, 
			# 	$teams{$team}{'player5'}, $teams{$team}{'pnum5'}, $teams{$team}{'player6'}, $teams{$team}{'pnum6'}, 
			# 	$teams{$team}{'Flt'}, 		$teams{$team}{'Pct'}, 	$teams{$team}{'Score'},  
			# 	$teams{$team}{'Award1'}, $teams{$team}{'Color1'}, 
			# 	$teams{$team}{'Award2'}, $teams{$team}{'Color2'}, $teams{$team}{'Reason'}, 
			# 	$teams{$team}{'RnkS1'}, $teams{$team}{'RnkS2'}, $teams{$team}{'RnkS3'}, 
			# 	$teams{$team}{'RnkO1'}, $teams{$team}{'RnkO2'}, $teams{$team}{'RnkO3'}, $teams{$team}{'Adjust'}
			# ) or die $dbh->errstr;

			# 	} else { # if each player has a unique award, write a record for
						 # each player -- for club games, this has never happened
			# foreach my $plyr (@{$teams{$team}{'players'}} ) {
			#		foreach my $field (@player_Fields) {
			#		$teams{$team}{$field}="" if not defined $teams{$team}{$field} ;
					# Get following fields from $teams{$team} hash
			#		if ($field eq 'GameId' or 
			#				$field eq 'club' or 
			#				$field eq 'player_pair_team' ) { 
			#			$teams{$team}{$field} =~ s/,/ /g; # remove stoopid commas
			#			print PLAYERS "$teams{$team}{$field},";
			#			next;
			#		} 
					# All other fields from $teams{$team}{$plyr} hash
			#		$teams{$team}{$plyr}{$field}="" 
			#			if not defined $teams{$team}{$plyr}{$field} ;
			#		$teams{$team}{$plyr}{$field} =~ s/,/ /g; # remove stoopid commas
			#		print PLAYERS $field eq 'id' ? "$teams{$team}{$plyr}{$field}" : "$teams{$team}{$plyr}{$field},";
			#	}
			#}
			# print PLAYERS "\n";

			if (!$dbh) {
				DBI->connect(
					"dbi:mysql:database=$dbname;host=$dbhost:3306", 
					$dbuname, $dbpwd, 
					{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
					) or die "Can't conect to db: $DBI::errstr";
			}
			$sth->execute(
			$teams{$team}{'GameId'}, $teams{$team}{'club'}, $teams{$team}{'player_pair_team'},
			$teams{$team}{'player1'}, $teams{$team}{'pnum1'}, $teams{$team}{'player2'}, $teams{$team}{'pnum2'}, 
			$teams{$team}{'player3'}, $teams{$team}{'pnum3'}, $teams{$team}{'player4'}, $teams{$team}{'pnum4'}, 
			$teams{$team}{'player5'}, $teams{$team}{'pnum5'}, $teams{$team}{'player6'}, $teams{$team}{'pnum6'}, 
			$teams{$team}{'Flt'}, 		$teams{$team}{'Pct'}, 	$teams{$team}{'Score'},  
			$teams{$team}{'Award1'}, $teams{$team}{'Color1'}, 
			$teams{$team}{'Award2'}, $teams{$team}{'Color2'}, $teams{$team}{'Reason'}, 
			$teams{$team}{'Rnk1S'}, $teams{$team}{'Rnk2S'}, $teams{$team}{'Rnk3S'}, 
			$teams{$team}{'Rnk1O'}, $teams{$team}{'Rnk2O'}, $teams{$team}{'Rnk3O'}, $teams{$team}{'Adjust'}
			) or die $dbh->errstr;

				# }
			#print "\t\tadding team $team to the team 'players' table\n";
			diag(2, "\t\tadding team $team to the team 'players' table\n");
		} # foreach team
		#print "\tFinished adding to the team 'players' table\n" if %teams;
		diag(1, "\tFinished adding to the team 'players' table\n") if %teams;

		} # unless BAM
		
	}

	#########################################################################
	############################   HANDSDD table - ##########################	
	#
	# HANDS table entries/board -- pairs only
	# hand record data, including DDS contract analysis	
	#
	#########################################################################
	if ( (! $opt_t or $opt_t =~ /^h/i ) and $event{'gametype'} eq 'pairs' ) {

		if (!$dbh) {
			DBI->connect(
				"dbi:mysql:database=$dbname;host=$dbhost:3306", 
				$dbuname, $dbpwd, 
				{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
				) or die "Can't conect to db: $DBI::errstr";
		}
		$sth_HANDS = $dbh->prepare( q{
			INSERT INTO handsdd
			( GameId,  			club,  				board_id, 		deal, 				
				gibdd, 				parNS, 				parEW, 				totalTrumps, 		
				totalTricks, 	parContract0, parContract1, parContract2 )
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) 
			}) or die $dbh->errstr;

	#   REMINDER
	# my @resultsFields = ('nsscore', 'nsmtchpts', 'ewmtchpts', 
	# 	'nspair', 'npnum', 'spnum',      'ewpair', 'epnum', 'wpnum',
	# 	'contractLevel', 'ContractDenom', 'Declarer', 'ContractResult', 
	# 	'ETF', 'round', 'OL', 'OLE', 'top', 'id' ) ;
	#NO!'ETF', 'round', 'OL', 'top', 'id' ) ;
		$sth_RESULTS = $dbh->prepare( q{
			INSERT INTO results
			( GameId,  			club,  					board_id, nsscore, 
				nsmtchpts, 		ewmtchpts, 			nspair, 	npnum, spnum, 
				ewpair,       epnum, wpnum,
				contractLevel, ContractDenom, Declarer, ContractResult, ETF, round, OL, OLE, top ) 
				VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
			}) or die $dbh->errstr;
		#print "\n\tPreparing to add to the 'handsdd' & 'results' tables\n";
		diag(1, "\n\tPreparing to add to the 'handsdd' & 'results' tables\n");

		foreach my $bdnum (sort numerically keys %boards ) {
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
			# my @HandsDDFields = ( 'GameId', 'club', 'board_id', 'deal', 'gibdd', 'parNS', 'parEW', 
			# 	'totalTrumps', 'totalTricks', 'parContract0', 'parContract1', 'parContract2', 'id' );
			foreach my $field (@HandsDDFields) {
				$boards{$bdnum}{$field} = "" if not defined $boards{$bdnum}{$field} ;
				if ($field eq 'gibdd') {
					print HANDSDD "'$boards{$bdnum}{$field}',"; # defeat integer conversion
				}	else {
					print HANDSDD $field eq 'id' ? "$boards{$bdnum}{$field}" : "$boards{$bdnum}{$field}," ;
				}
			}
			print HANDSDD "\n";

			if (!$dbh) {
				DBI->connect(
					"dbi:mysql:database=$dbname;host=$dbhost:3306", 
					$dbuname, $dbpwd, 
					{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
					) or die "Can't conect to db: $DBI::errstr";
			}
			$sth_HANDS->execute(
				$GameId, $event{'club'}, $bdnum, $boards{$bdnum}{'deal'}, 	
				$boards{$bdnum}{'gibdd'}, $boards{$bdnum}{'parNS'}, $boards{$bdnum}{'parEW'}, 
				$boards{$bdnum}{'totalTrumps'},
				$boards{$bdnum}{'totalTricks'},  $boards{$bdnum}{'parContract0'}, 
				$boards{$bdnum}{'parContract1'}, $boards{$bdnum}{'parContract2'} 
			) or die $dbh->errstr;
			#print "\t\tadding board $bdnum to the 'handsdd' table\n";
			diag(2, "\t\tadding board $bdnum to the 'handsdd' table\n");

			if ( not exists $boards{$bdnum}{'results'} ) {
				print STDERR "resultsref not found for board $bdnum, $jf\n" ;
				next;
			}

	#########################################################################
	############################   RESULTS table - ##########################	
	#
	# RESULTS table = essentially BWS data - pairs games only
	#
	#########################################################################

	#   REMINDER
	# my @resultsFields = ('nsscore', 'nsmtchpts', 'ewmtchpts', 
	# 	'nspair', 'npnum', 'spnum',      'ewpair', 'epnum', 'wpnum',
	# 	'contractLevel', 'ContractDenom', 'Declarer', 'ContractResult', 
	#NO!'ETF', 'round', 'OL', 'top', 'id' ) ;
	# 	'ETF', 'round', 'OL', 'OLE', 'top', 'id' ) ;
			my $resultsref = $boards{$bdnum}{'results'}; # array ref
			my $timesplayed = scalar @{$resultsref} ;
			
	# each json file contains only 1 section except for CAR games with 2
	# sections combined.  In that case, a CAR game will be listed twice.  So
	# don't loop thru the $sectionlist
			$event{'section'} = $sectionlistref->[0]; # add this key
			$section = $event{'section'}; # will come in handy later

			foreach my $timePlayed (0 .. ($timesplayed-1) ) {
				# added fields for table 'results'
				print RESULTS "$GameId, $event{'club'}, $bdnum,";

				my $nsscore   = ${$resultsref->[$timePlayed]}[0];
				my $nsmtchpts = ${$resultsref->[$timePlayed]}[1];
				my $ewmtchpts = ${$resultsref->[$timePlayed]}[2];
				print RESULTS "$nsscore,$nsmtchpts,$ewmtchpts,";

				# Insert pnum1 + pnum2 following each nspair and ewpair, to avoid a mysql join
				# in results queries for each player, since results refer to pairids, NOT pnums.

				# Messy details:
				# pair/player_id 'player_pair_team' looks like <section><pairnum>[<direction>]
				
				# Mitchell                  "pairs":{"A4E": ...}
				# OneWinner, including indy "pairs":{"A4": ...}

				# Contrast how pairs are named in the several types of json "results" hashes:
				# CAR Mitchell:
				# "7":{"results":[
				#             v      v
				# [620,3,14,"A9N","A10E",4,"H","W",0,0,4,"D9"],
				# [ ... ]
				# [100,15,2,"B1N","B10E",4,"H","W",-1,-1,2,"D7"]
				# ] }

				# single sectionMitchell: 
				# "7":{"results":[
				#           v    v
				# [50,1,7,"2N","10E",3,"N","S",-2,-2,5,"D9"],
				# [ ... ]
				# [50,4,4,"11N","5E",3,"S","N",-1,-1,7,"D7"]
				# ] }

				# OneWinner:
				# "7":{"results":[
				#          v   v
				# [50,0,2,"1","2",2,"N","W",-1,-1,4,"D9"],
				# [ ... ]
				# [80,2,0,"6","3",5,"N","W",-4,-1,3,"D7"]
				# ] }

				# indy:
				# "7":{"results":[
				#           v     v
				# [50,0,2,"6+1","5+4",2,"N","W",-1,-1,4,"D9"],
				# [80,2,0,"8+2","3+7",5,"N","W",-4,-1,3,"D7"]
				# ] }

				# BAM: teams, sort of; but each team has a NS pair as well as an EW pair
				# "7":{"results":[
				#           v    v
				# [50,1,7,"1N","7E",3,"N","S",-2,-2,5,"D9"],
				# [ ... ]
				# [50,4,4,"7N","1E",3,"S","N",-1,-1,7,"D7"]
				# ] }

				my $nspair    = ${$resultsref->[$timePlayed]}[3]; # like "3" "3N" "A3N" but if Indy "3+5"
				my $ewpair    = ${$resultsref->[$timePlayed]}[4]; # "
				my ($nspairid, $ewpairid,   $npairid, $spairid, $epairid, $wpairid);
				my ($nspnum1, $nspnum2, $ewpnum1, $ewpnum2);         # normal pairs game
				my ($n, $s, $e, $w, $npnum, $spnum, $epnum, $wpnum); # indy players

				# translate the results' pairid to match the pairs' 'player_pair_team'; e.g. 
				#             'results' 'pairs'
				# OneWinner     "3"   -> "A3"         -- prepend 'section'
				#     Mitchell  "3E"  -> "A3E"        -- prepend 'section'
				#     BAM       "3E"  -> "A3"         -- strip 'N' or 'E', prepend 'section'
				#     OneWinner "3"   -> "A3"         -- prepend 'section'
				#     indy      "3+5" -> "A3" + "A5"  -- prepend 'section'
				# CAR Mitchell  "A3E" -> "A3E"  -- don't prepend 'section'
				if ( $isMitchell or ($isOneWinner and not $isIndy) ) {
					$nspairid = ($isCAR ? '' : $section) . $nspair;
					$ewpairid = ($isCAR ? '' : $section) . $ewpair;
					# if ( $nspairid eq $nspair or $ewpairid eq $ewpair ) {
					#	  print "$GameId bd $bdnum, timePlayed $timePlayed: nspairid=$nspairid, ewpairid=$ewpairid,\n";
					# }
					# oddball case from 150714E where OneWinner game results array have
					# "6N" vs "8E" instead of "6" vs "8" so if isOneWinner strip trailing
					# 'N' and 'E' leftover from some early version of ACBLmerge.pl
					if ($isOneWinner) {
						$nspairid =~ s/N//; 
						$ewpairid =~ s/E//;
					}

					$nspnum1 = defined $pairs{$nspairid}{'pnum1'} ? $pairs{$nspairid}{'pnum1'} : '' ;
					$nspnum2 = defined $pairs{$nspairid}{'pnum2'} ? $pairs{$nspairid}{'pnum2'} : '' ;
					$ewpnum1 = defined $pairs{$ewpairid}{'pnum1'} ? $pairs{$ewpairid}{'pnum1'} : '' ;
					$ewpnum2 = defined $pairs{$ewpairid}{'pnum2'} ? $pairs{$ewpairid}{'pnum2'} : '' ;
					# print "$GameId Mtchl=$isMitchell, 1wnr=$isOneWinner, indy=$isIndy, bd $bdnum, timePlayed $timePlayed: n=$nspairid:$nspnum1, s=$nspairid:$nspnum2, e=$ewpairid:$ewpnum1, w=$ewpairid:$ewpnum2,\n";

				} elsif ($isIndy) { # N & S & E & W each have distinct playerids
					($n) = $nspair =~ /(\d+)\+\d+/; # 6 from '6+1'
					($s) = $nspair =~ /\d+\+(\d+)/; # 1 from '6+1'
					($e) = $ewpair =~ /(\d+)\+\d+/; # 5 from '5+4'
					($w) = $ewpair =~ /\d+\+(\d+)/; # 4 from '5+4'
					# if ( $n eq '' or $s eq '' or $e eq '' or $w eq '' ) {
					# 	print "$GameId timePlayed $timePlayed: n=$n, s=$s, e=$e, w=$w,\n";
					# next;
					# }
					$npairid = $section . $n; # 'A3'
					$spairid = $section . $s; # 'A5'
					$epairid = $section . $e; # 'A2'
					$wpairid = $section . $w; # 'A1'

					# print "$GameId timePlayed $timePlayed: n=$npairid, s=$spairid, e=$epairid, w=$wpairid,\n";

					$nspnum1 = defined $pairs{$npairid}{'pnum1'} ? $pairs{$npairid}{'pnum1'} : '' ;
					$nspnum2 = defined $pairs{$spairid}{'pnum1'} ? $pairs{$spairid}{'pnum1'} : '' ;
					$ewpnum1 = defined $pairs{$epairid}{'pnum1'} ? $pairs{$epairid}{'pnum1'} : '' ;
					$ewpnum2 = defined $pairs{$wpairid}{'pnum1'} ? $pairs{$wpairid}{'pnum1'} : '' ;

					# print "$GameId              n=$nspnum1, s=$nspnum2, e=$ewpnum1, w=$ewpnum2,\n";
				} elsif ($event{'gametype'} =~ /BAM/i ) {
				# example BAM results, $nspair ~ 1N $ewpair ~ 7E, & corresponding %pairs keys = A1 & A7.  Yuck.
				# team 1s pairs key is 'A1'; so strip off 'N' or 'E' from $nspair and $ewpair, and prepend 'section'
				# Now you have the pairs (team actually) key

					$nspair   =~ s/N// ; # leaving only number
					$ewpair   =~ s/E// ;
					$nspairid = $section . $nspair; # prepend section: now A1
					$ewpairid = $section . $ewpair; # prepend section: now A7

					$nspnum1 = defined $pairs{$nspairid}{'pnum1'} ? $pairs{$nspairid}{'pnum1'} : '' ; # N
					$nspnum2 = defined $pairs{$nspairid}{'pnum2'} ? $pairs{$nspairid}{'pnum2'} : '' ; # S
					$ewpnum1 = defined $pairs{$ewpairid}{'pnum3'} ? $pairs{$ewpairid}{'pnum3'} : '' ; # E
					$ewpnum2 = defined $pairs{$ewpairid}{'pnum4'} ? $pairs{$ewpairid}{'pnum4'} : '' ; # W

				# reminder: for team 1, say
				# $pairs{'A1'}{'player1'} = "Mary Alice Seville"
				# $pairs{'A1'}{'pnum1'} 	= "3637921"
				# $pairs{'A1'}{'player2'} = "Janice Boger"
				# $pairs{'A1'}{'pnum2'} 	= "6449360"
				# $pairs{'A1'}{'player3'} = "Gayanne Alexander"
				# $pairs{'A1'}{'pnum3'} 	= "6741460"
				# $pairs{'A1'}{'player4'} = "Laura Shi"
				# $pairs{'A1'}{'pnum4'}   = "2931044"
				}
				# test below shouldn't ever be true now (... after adding the "defined"
				# test for all of the nsewpnumx vars above)
				if ( not defined $nspnum1 or not defined $nspnum2 or not defined $ewpnum1 or not defined $ewpnum2 ) {
					print "$GameId isCAR=$isCAR, Mtchl=$isMitchell, 1wnr=$isOneWinner, indy=$isIndy, bd $bdnum, timePlayed ";
					print "$timePlayed: n=$nspairid:$nspnum1, s=$nspairid:$nspnum2, e=$ewpairid:$ewpnum1, w=$ewpairid:$ewpnum2,\n";
					# next;
				}
				print RESULTS "$nspair,$nspnum1,$nspnum2,$ewpair,$ewpnum1,$ewpnum2,";

				# contract level, denom, declarer, result
				${$resultsref->[$timePlayed]}[5] = '' if (not defined ${$resultsref->[$timePlayed]}[5] ) ;
				${$resultsref->[$timePlayed]}[6] = '' if (not defined ${$resultsref->[$timePlayed]}[6] ) ;
				${$resultsref->[$timePlayed]}[7] = '' if (not defined ${$resultsref->[$timePlayed]}[7] ) ;
				${$resultsref->[$timePlayed]}[8] = '' if (not defined ${$resultsref->[$timePlayed]}[8] ) ;

				# ETF
				${$resultsref->[$timePlayed]}[9] = '' if (not defined ${$resultsref->[$timePlayed]}[9] ) ;

				# Round
				# 'Round' is not numeric if OL inadvertantly got inserted here => merge version < 2.4
				if (defined ${$resultsref->[$timePlayed]}[10] ) {
					if (${$resultsref->[$timePlayed]}[10] =~ /\D+/ ) { # if 'round' is not numeric
						warn "JSON file $jf 'round' has OL info\n" ;
						# put the OL in element 11 where it belongs; clear 'round'
						${$resultsref->[$timePlayed]}[11] = ${$resultsref->[$timePlayed]}[10] ;
						${$resultsref->[$timePlayed]}[10] = '' ;
					}
				} else { ${$resultsref->[$timePlayed]}[10] = '' ;
				}

				# OL
				${$resultsref->[$timePlayed]}[11] = '' if (not defined ${$resultsref->[$timePlayed]}[11] ) ; 

				# OLE
				${$resultsref->[$timePlayed]}[12] = '' if (not defined ${$resultsref->[$timePlayed]}[12] ) ; 

				# 'top' from "events" table for convenience
				if (defined $event{'top'}) {
					# ${$resultsref->[$timePlayed]}[12] = $event{'top'} ; # move by 1 for OLE
					${$resultsref->[$timePlayed]}[13] = $event{'top'} ;
				}
				else {
					# ${$resultsref->[$timePlayed]}[12] = ''; # move by 1 for OLE
					${$resultsref->[$timePlayed]}[13] = '';
				}

				my $restOfLine = join ",", @{$resultsref->[$timePlayed]}[5..12];
				print RESULTS "$restOfLine,\n";  # add null id field

				if (!$dbh) {
					DBI->connect(
						"dbi:mysql:database=$dbname;host=$dbhost:3306", 
						$dbuname, $dbpwd, 
						{AutoCommit=>1,RaiseError=>1,PrintError=>0, mysql_ssl  => 1}
						) or die "Can't conect to db: $DBI::errstr";
				}
				$sth_RESULTS->execute(
					$GameId, $event{'club'}, $bdnum, 
					$nsscore, $nsmtchpts, $ewmtchpts, 
					$nspair, $nspnum1, $nspnum2,
					$ewpair, $ewpnum1, $ewpnum2,
					${$resultsref->[$timePlayed]}[5], 
					${$resultsref->[$timePlayed]}[6], ${$resultsref->[$timePlayed]}[7],
					${$resultsref->[$timePlayed]}[8], 
					${$resultsref->[$timePlayed]}[9], ${$resultsref->[$timePlayed]}[10],
					${$resultsref->[$timePlayed]}[11],
					${$resultsref->[$timePlayed]}[12],
					${$resultsref->[$timePlayed]}[13]
				) or die $dbh->errstr;
			} # timeplayed
			#print "\t\tadding results from board $bdnum to the 'results' table\n";
			diag(2, "\t\tadding results from board $bdnum to the 'results' table\n");
		} # bdnum
		#print "\tFinished adding to the 'handsdd' & 'results' tables\n";
		diag(1, "\tFinished adding to the 'handsdd' & 'results' tables\n");
	} # handsdd & results are joined at the hip; can't easily separate them

	$dbh->disconnect;

	# exit;
}

sub diag {
	my ($level, $msg) = @_;
	return if $level > $DIAG;
	# print "$msg\n";
	print "$msg"; # omit \n
}

sub parseAward {
	# For Inst Matchpoint, STaC, NAP & GNT events, gold, red silver and black
	# points are awarded.  Split the Award field(s) if there is a comma
	# and split again by space. Assign multiple awards to Award1/Color1
	# & Award2/Color2  Return up to 4 values.
	#
	# Awardstring can look like:
	#"Awards":"1.00 Gold,1.63 R/B" 
	#
	# or, alas
	#
	# "Awards":""
	#
	# or for teams,
	# "Nick Warden" :{"Awards":"0.14 Gold,2.56 Blk","pnum":"2173700"}, more than one color award
	# "Cheryl Baker":{"Awards":"5.00 (A)",          "pnum":"8696667"}	Blk Overall/Section award
	# "Roger Barker":{"Awards":"0.52",              "pnum":"3997766"}, Blk match award
	#
	# N.B. the unfortunate arrangement of award arguments - value:key, value:key
	# Sigh.

	my ($awardstring) = @_ ;
	return ('','','','') if ! $awardstring ;
	my ( %sortedawards, @returnlist, %awardhash ) ; 

	my @awards = split /,/, $awardstring, 2 ; # max of 2 award pigments 

	foreach my $award ( @awards ) {
		$award =~ s/^\s*//; # strip leading space!
		($value, $color) = split / /, $award ; # hoping no stray white space WRONG!
		# awardhash keys might be the color, NOT the value, which might
		# not be unique!
		$color = 'Blk' if ! $color ; # for homestyle pairs and Swiss team match award, 
		                         		 # only value is present in the awardstring

		# sometimes "Awards":"5.00 (A)" => $value = "5.00", key= $color="(A)"
		if ($color =~ /\(\w\)/) { # e.g. (A) or (C) ; check for STaC game
			$value .= " $color"; # put (A) back with 5.00
			$color = 'Blk'; # override later if STaC or sectional
		}
		$awardhash{$color} = $value ; 
	}
	foreach my $clr (sort keys %awardhash) {
		push @returnlist, ( $clr, $awardhash{$clr} ) ;
	}

	return ( @returnlist ) ; # color1, value1, color2, value2
}
					
sub getpnum {
	my $nametocheck = $_[0];
	$nametocheck =~ s/^\s+//; # strip leading spaces
	$nametocheck =~ s/\s+$//; # strip trailing spaces

	return "no name" if $nametocheck eq '';

	# firstname=1st word; lastname=the remainder - handles "Catherine" "Van Fleet", 
	# but not "Mary" "Alice Seville"  sigh.
	my ($firstname,$lastname)  = split /\s+/, $nametocheck, 2;
	if (defined $firstname) {
		$firstname =~ s/^\s+//; $firstname =~ s/\s+$//;
	}

#	 if nametocheck has only 1 word, assume it is lastname
	if (not defined $lastname) {
		if (not defined $firstname) {
			return "never happen name=\' \'?"; # not sure how this happens, but don't search for ''!
		} else {
			$lastname = $firstname; 
			$firstname = '';
		}
	}
	# debug
	# print "$nametocheck ($lastname, $firstname) needs a pnum\n";

	if ($lastname =~ /^Ko/i) {
		if ($firstname eq 'Hon-Chung' ) { # help Hon
			return '9747613';
		}
	}
	if ($lastname =~ /^P Perchellet/i) {
		if ($firstname eq 'J' ) { # help J P
			return '3575624';
		}
	}
	if ($lastname =~ /^Alice Seville/i) {
		if ($firstname eq 'Mary') { # help MA
			return '3637921';
		}
	}
	if ($lastname =~ /^Ann Beelart/i) {
		if ($firstname eq 'Mary') { # help the big cheese
			return '1760335';
		}
	}
	if ($lastname =~ /^Dodds/i) {
		if ($firstname eq '' or $firstname eq 'Bob' or $firstname eq 'Robert') { # help Robert
			return '#10137';
		}
	}
	if ($lastname =~ /^Huffman/i) {
		if ($firstname eq '') { # help Robbie
			$firstname  = 'Robbie';
			return 5782791;
		}
	}
	if ($lastname =~ /^Downing/i) {
		if ($firstname =~ /Kari/i) { # help Kathi
			$firstname  = 'Kathi';
			return 9118438;
		}
	}
	if ($lastname =~ /^Clark/i) {
		if ($firstname =~ /Dolores/i) { # help Delores
			$firstname  = 'Delores';
			return 7507046;
		}
	}
	if ($lastname =~ /^Reid/i) {
		if ($firstname =~ /Airelle/i) { # help Arielle
			$firstname  = 'Arielle';
			return '#10436';
		}
	}
	if ($lastname =~ /^Bernard/i) {
		if ($firstname =~ /Cheryl/i) { # help Sheryl
			$firstname  = 'Sheryl';
			return 5926114;
		}
	}
	if ($lastname =~ /Van Fleet/i) {
		if ($firstname =~ /byron/i or $firstname =~ /brian/i) { # help Bryon
			$firstname = 'Bryon';
			return 9130764;
		}
	}
	if ($lastname =~ /^VanFleet/i) {
		if ($firstname =~ /Cather/i) { # help Catherine
			$lastname  = 'Van Fleet';
			return 6057667;
		}
	}
	if ($lastname =~ /^Dee Shippen/i) {
		$firstname = 'Dee'; # help Mary Anne
		$lastname  = 'Shippen';
		return '#10633';
	}
	if ($lastname =~ /^Ann Deagen/i) {
		$firstname = 'Mary Anne'; # help Mary Anne
		$lastname  = 'Deagen';
		return 1354027;
	}
	if ($lastname =~ /^Edwards/i) {
		if (($firstname =~ /Bill/i) ) { # help William Edwards
			$firstname  = 'William';
			return 8210012;
		}
	}
	if ($lastname =~ /^Weber/i) {
		if (($firstname =~ /Misty/i) ) { # help Mysti Weber
			$firstname  = 'Mysti';
			return 8011346;
		}
	}
	if ($lastname =~ /Warrant/i) {
		if ($firstname =~ /Rhonda/i) {
			$lastname  = 'Mueller-Warrant';
			return 8014205;
		} elsif ($firstname =~ /George/i) { # help Rhonda & George
			$lastname  = 'Mueller-Warrant';
			return 5892090;
		}
	}
	if ($lastname eq 'Baker') {
		if ($firstname eq '') {
			$firstname = 'Cheryl';
			return 8696667;
		}
	}
	if ($lastname eq 'Cole') {
		if ($firstname eq '') {
			$firstname = 'Dee';
			return '#10103';
		}
	}
	if ($lastname =~ /^huffman/i) {
		if ($firstname eq '' ) {
			$firstname = 'Robbie'; 
			return 5782791;
		}
	}
	if ($lastname =~ /^edmonds/i) {
		if ($firstname =~ /William/i) {
			$firstname = 'Bill'; 
			return 8270805;
		}
	}
	if ($lastname =~ /^kuykenda/i) {
		$lastname = 'kuykendall';
		$firstname = 'Lila'; 
		return 7639538;
	}
	if ($lastname =~ /^Knots/i) {	
		$lastname = 'Knotts';
		$firstname = 'Joe'; 
		return '#10266';
	}
	if ($lastname =~ /^knecht-minor/i) {
		$lastname = 'Knecht-Miner';
		$firstname = 'Kathy'; 
		return '#10264';
	}
	if ($lastname =~ /^Anemaei/i) {
		$lastname = 'Anemaet';
		$firstname = 'Jos'; 
		return 5231205;
	}
	if ($lastname =~ /^Bessis/i) {
		$lastname = 'Besses';
		$firstname = 'Jerry'; 
		return '#10034';
	}

#	if ($lastname =~ /Swartzendruber/i) {
#		if ($firstname =~ /Dorris/i) {
#			$firstname = 'Doris'; 
#		}
#	}

	if ($lastname =~ /^Edell/i) {
		if ($firstname =~ /marrium/i) {
			$firstname = 'Miriam'; 
			return '#10145';
		}
	}
	if ($lastname =~ /^beth/i) {
		$lastname = 'Lanier';
		if ($firstname =~ /maryl*/i) { # help Mary Beth Lanier
			$firstname = 'Mary Beth'; 
			return 9176853;
		}
	}
	if ($lastname =~ /^anne/i) {
		$lastname = 'Burke';
		if ($firstname =~ /mary/i) { # help Mary Anne Burke
			$firstname = 'Mary Anne'; 
			return '#10680';
		}
	}
	if ($lastname eq 'Murray') {
		if ($firstname =~ /Marshal/i) { # help Marshall
			$firstname = 'Marshall'; 
			return 2173549;
		}
	}
	if ($lastname eq 'Bunker') {
		if ($firstname =~ /\s*Liz/i) { # help Liz
			$firstname = 'Elizabeth'; 
			return 5316707;
		}
	}
	if ($lastname =~ /^overholser/i) {
		if ($firstname =~ /jphn/i) { # help John Overholser
			$firstname = 'John'; 
			return 1810758;
		}
	}
	if ($lastname =~ /^lou/i) {
		$lastname = 'McCormick';
		if ($firstname =~ /mary/i) { # help mary lou mccormick
			$firstname = 'Mary'; 
			return 9469672;
		}
	}
	if ($lastname =~ /Mc\s*Kee/i) {
		if ($firstname =~ /David/i) { # help David Mc Kee be David McKee
			$lastname = 'McKee';
			return '#10334';
		}
	}
	if ($lastname =~ /^selberg/i) {
		if ($firstname =~ /^al/i) { 
			$firstname = 'Allan'; # help Alan become Allan
			return 1127454;
		}
	}
	if ($lastname =~ /^Sailor/i) {
		$firstname = 'Michael'; # help Mike
		return 5782708;
	}

	if ($lastname =~ /^Lauw/i) {
		if ($firstname eq 'Hian'  ) {
			$firstname = 'Ian'; # help John
			return 3076954;
		}
	}
	if ($lastname =~ /^Sarden/i) {
		if ($firstname eq ''  ) {
			$firstname = 'Nick'; # help Nick
		}
	}
	if ($lastname =~ /^Crutcher/i) {
		$firstname = 'Luarell'; # help Luarell
		return 5932084;
	}
	if ($lastname =~ /^Findley/i) {
		$lastname = 'Findlay'; # help Victoria
		return 1810928;
	}
	if ($lastname =~ /^Fridley/i) {
		$lastname = 'Findlay'; # help Victoria
		return 1810928;
	}
	if ($lastname =~ /^Flame/i) {
		$lastname = 'Flamme'; # help Marie
		return 5193184;
	}
#	if ($lastname =~ /Sheih/i) {
#		$lastname = 'Hseih'; # help Avery what about Adrian?
#		$firstname = 'Avery' ;
#	}
	if ($lastname =~ /Doe/i) {
		$firstname = 'Jane';
		return '#10645';
	}
	if ($lastname =~ /Funk/i) {
		$lastname = 'Frunk'; # help Edna
		return 9527761;
	}
	if ($lastname =~ /Mc Cuaig/i) {
		$firstname = 'Karen' ; # help Karen out
		$lastname = 'McCuaig' ; 
		return 6754090;
	}
	if ($firstname =~ /Ilene/i) {
		$firstname = 'Eileen' ; # help Eileen out
		if ($lastname eq 'Boal') {
			return 3880427;
		}
	}
	if ($lastname =~ /Moreno/i) {
		$firstname = 'Caitlin' ; # help Katie out
		return 4976037;
	}
	if ($lastname =~ /Vanova/i) {
		$lastname =~ s/Vanova/Vanover/ ; # help Debbie out
		return 9605428;
	}

	if ( ($firstname =~ /Paul/i) and ($lastname =~ /Adams/i) or
	     ($firstname =~ /T/)   and ($lastname =~ /Paul Adams/i) ) {
		$firstname = 'T Paul'; $lastname = 'Adams';
		return 9475117;
	} # T Paul is worth the effort

	# if it comes that, compare only truncated first names
	my $firstnm = substr $firstname, 0, 2 ;

	my $fnhit = 0; my $lnhit = 0; my $trunfirstnm = '' ;
	my (@lnmatchedlist, @trfnmatchedlist);

# 				- reminder -
#	$pnum      = $sortedpnumname[$idx]->[0] ;
#	$firstname = $sortedpnumname[$idx]->[1] ;
#	$lastname  = $sortedpnumname[$idx]->[2] ;

	foreach my $listref ( @sortedpnumname ) {
		# if (lc($lastname) eq lc($listref->[2]) ) {
		#		if ( lc($firstname) eq lc($listref->[1]) ) {
		my $pn = $listref->[0] ;
		my $fn = $listref->[1] ;
		my $ln = $listref->[2] ;

		if (lc($lastname) =~ /^$ln$/i ) {
			if ( lc($firstname) =~ /^$fn$/i ) {
				warn "Inserted pnum $listref->[0] for $nametocheck\n";
				return $pn ; # return the pnum
			} else {
				# print "$lastname match $ln, but $firstname didn't match $fn?\n";
				# debug - didn't find exact match yet, so save this ln match
				# print "found match for ln $lastname: listref= $listref->[0], $listref->[1], $listref->[2] \n";
				$lnhit++ ; # found a ln match, but not fn; are there others? count ln hits
				push (@lnmatchedlist, $listref); # save match, hope there's more fns
			}
		} else {
			last if ($lnhit); # exit once we have a hit, followed by no hits (since we sorted the 
												# list by last name we know there are no more hits possible.)
		}
	}
	#debug
	# print "found $lnhit hits for lname $lastname\n";

	# after finishing the lnm search loop, did we find any matches? No, since we
	# already tried to match full fn.  Instead, look for truncated fn match

	if ($lnhit == 1) { # we found a last name match, yay. better confirm fn match too.
		if ($firstname eq '')  { # no need to check when fn is blank
			warn "Inserted pnum $lnmatchedlist[0]->[0] for sole ln matched $nametocheck\n";
			return $lnmatchedlist[0]->[0] ; # return the pnum
		}
		# compare truncated firstnm and match trunfirstnm
		$trunfirstnm = substr $lnmatchedlist[0]->[1], 0, 2 ;
		if ( lc($firstnm) eq lc($trunfirstnm) ) { # maybe trun match
			warn "Inserted pnum $lnmatchedlist[0]->[0] for trun ln matched $nametocheck\n";
			return $lnmatchedlist[0]->[0] ; # return the pnum
		} else {
			warn "Found last name match for $nametocheck, but no match for fn $firstname \n";
			warn "Add $nametocheck to the Player DB PLINFOaddnames.\n";
			return "";
		}

	} elsif ($lnhit > 1) { # drat, >1 last name matched, no exact fn match; make a list with fns
		foreach my $listref ( @lnmatchedlist ) {
			# impossible case
			if ( lc($firstname) eq lc($listref->[1]) ) { # found exact fn match
				warn "Inserted pnum $listref->[0] for fn matched $nametocheck\n";
				return $listref->[0]; # return the pnum
			}
			# truncate first names in lnmatched list & compare w/$firstnm
			$trunfirstnm = substr $listref->[1], 0, 2 ;
			if ( lc($firstnm) eq lc($trunfirstnm) ) {
				$fnhit++ ; # found a truncated first name match; are there others? count fnhits
				push (@trfnmatchedlist, $listref); # save this list (full first name), hope there's only 1 match
			} else {
				last if ($fnhit); # exit fn search once we have a fnhit, followed by no fnhits (since we also sorted 
													# the list by first name we know there are no more
													# fnhits possible.) ?? shouldn't have to ever take
													# this 'else' branch, since @lnmatchedlist contains
													# only players who matched lastname, right?  Oh,
													# wait, we're narrowing the search to trunfirstnm.
			}
		}

		# debug
		# print "found $fnhit hits for trun $firstnm\n";

	# are there any trun fn matches?

		if ($fnhit == 1) { # we found a unique trun firstnm match, yay.
			warn "Inserted pnum $trfnmatchedlist[0]->[0] for fn matched $nametocheck\n";
			return $trfnmatchedlist[0]->[0]; # return the pnum

		} elsif ($fnhit > 1) { # Hmm, now what?? >1 trun fn match found; compare full fns?
			# debug 
			# print "Multiple potential $lastname matches found for $nametocheck:\n";
			foreach my $listref ( @trfnmatchedlist ) {
				if ( lc($firstname) eq lc($listref->[1]) ) { # maybe full fn matches Eleanor Carlson!
					warn "Inserted pnum $listref->[0] for fn matched $nametocheck\n";
					return $listref->[0]; # return the pnum
					# print "\t$listref->[0] $listref->[1]\n";
				} else {
			    warn "Found last name match $lastname, but $listref->[1] doesn't match $nametocheck\n";
				}
			}
			warn "No pnum inserted\n";
			warn "Add $nametocheck to the Player DB PLINFOaddnames.\n";
			return "";
		}
	} else { # lnhit == 0 - no last name match found
		# debug 
		warn "No match for $nametocheck\n";
		warn "Add $nametocheck to the Player DB PLINFOaddnames.\n";
		return "";
	}

	warn "No match for $nametocheck\n";
	warn "Add $nametocheck to the Player DB PLINFOaddnames.\n";
	return "";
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

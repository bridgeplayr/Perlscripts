#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Std;
use File::Basename;
use File::Copy;
use Cwd 'abs_path';
use DBI;
# operate as an ftp client
use MyFTP; # provides 'lcd' command, but method 'new' has new syntax

#######################################################################
#
# Input: .xml file(s)
#
#	Internal operations:
# 	- produce a corrected TXT file containing correct ACBL awards in 
# 		subdir .\Corrected
# 	- Execute ACBLmerge.pl using this new "Corrected" TXT file, which 
# 		produces:
# 		- new .HTM & _iPhone.HTM & .json results files in my archive, then
# 			- Upload new .TXT & .HTM & _iPhone.HTM & .json files to club website
# 			- SQL UPDATE new 'player' table in MySQL db from the new .json file
#
# This script ia a multiple-step process and must be preceded by a manual step:
#
# 1) Browse to ACBL's Corvallis club website: https://my.acbl.org/club-results/138248 
# 												or 
# 					to ACBL's Albany club website:    https://my.acbl.org/club-results/196253
#
# 	A) Select the game-of-interest from the list of date-ordered games, 
# 		 then click on the "Results" link.
#
# 	B) At top-right of "Results" page is a list of files available for download:
# 			ACBLscore Gamefile
#				Handrecord File (PBN)
#				Contract Information File (BWS)
#				* Initial Usebio (XML)
#				* Processed Usebio (XML)
#	
#			 The latter two files are available ONLY to users who are registered with ACBL as users 
#			 having "Results management privileges."  ACBL allows access to the Usebio files only to 
#			 those users, and they must be logged in a separate browser window.  
#			 If you are not yet logged in, you may do so via the "LOGIN" link in the upper-right 
#			 corner.  After logging in, return to the previous webpage and refresh.  New files
#			 will become visible.
#
#		C) Once the "Processed Usebio (XML)" link appears, click on it and save the file to the
#			 appropriate results path on the local drive: e.g.
#			 for game 260803A, the Usebio filename is: 
#			 		1785799185-VYKOuBcvHk@260803.ACA.xml
#			 Save it to, e.g.:
#			 		H:\albanycorvallisbridgeclub.org\game_scores\Albany_results\2026\08
#
#	2) Call <this> script with an arg list containing XML file(s), then stand back!
#			Execute for a single XML file:
#				C:\Corvallis_results\2026\08> perl PropagateXMLscores.pl 1785799185-VYKOuBcvHk@260803.ACA.xml 
#
# 		Process multiple previously-downloaded XML files:
#				C:\Corvallis_results\2026> perl PropagateXMLscores.pl *\*.xml 
#
# 	The script modifies the existing TXT file by correcting the awards.  
# 	Script \Perlscripts\ACBLAwardUpdater.pl produces the new results TXT file 
# 	in subdir ./Corrected 
# 	next ACBLmerge.pl processes the game, also producing new
# 	.HTM, _iPhone.HTM, and .json files in ./Corrected.  
#
# 	Then, SQL UPDATE commands update my MySQL 'players' table with the new awards. If
# 	this game has not been previously UPDATEd to MySQL, all tables are uploaded.
#
# 	Lastly, the ./Corrected files are uploaded to the club website via ftp->put.
#
#
# On the command line, capture STDERR in an error file, and look for issues afterward.  
#
# There are many output files from ACBLmerge, so it's difficult to decide how to
# evaluate success when running it.  Good luck.  Look for messages in the error file.
# 
#
#
# Data struct %gm:
# $gm = {
#     gameid  => '260810',
#     MAE			=> 'M' or 'A' or 'E'
#
#     srcpath => "H:\Documents\bridge\albanycorvallisbridgeclub.org\game_scores\Albany_results\2026\08"
#
# 		clubresultsdir => 'Albany' or 'Corvallis' or 'NewDeal'
#
#     clubDB	=> 'Albany Duplicate Bridge C' or 
#     					 'Corvallis Duplicate Bridg' or   N.B. Similar name!
#     					 'Corvallis New Deal Bridge Club' N.B. Similar name!
#
#     date		=> 'August 10, 2026'
#     files   => {
#         gm    => '260810.ACA',
#         HR    => '260810A.{pbn|dup|bri]',
#         pdf   => '260810A.pdf',
#         BWS   => '260810A.BWS',
#     },
#     flags   => {
#        has_gm  => 0 or 1
#        has_HR  => 0 or 1
#        has_pdf => 0 or 1
#        has_BWS => 0 or 1
#        has_TXT => 0 or 1
#    	},
#    	sections => {
#        A => {
#     			 event			=> 'Tuesday Afternoon Open Pairs'
#            TXT  			=> '260810AA.TXT',
#            HTM  			=> '260810AA.HTM',
#            iPhone 		=> '260810AA_iPhone.HTM',
#            json 			=> '260810AA.json',
#            plus 			=> '260810AAplus.pbn',
#     			 maxStrat 	=> 'None'
#        		 pairsTeams => 'PAIRS' or 'TEAMS'
#        },
#        B => {
#     			 event			=> 'Tuesday Afternoon 0-300 Pairs' <---section B not Open !! 
#            TXT  			=> '260810AB.TXT',                          ^
#            HTM  			=> '260810AB.HTM',                          |
#            iPhone 		=> '260810AB_iPhone.HTM',                   |
#            json 			=> '260810AB.json',                         |
#            plus 			=> '260810ABplus.pbn',                      |
#     			 maxStrat 	=>  300 <-- this drives the 'event' string -|
#        		 pairsTeams => 'PAIRS' or 'TEAMS'
#        },
#    },
# } ;
 
# 11/22/2026  Added ftp credentials' retrieval from config.pl instead of
# embedding them.  This allows this script to be safely added to my PS repo.
# Modified DBI->connect to add ', mysql_ssl  => 1' to the option hash.


# ------------------------------------------------------------
# Script name + path helpers
# ------------------------------------------------------------
(my $bname = $0)	  =~ s/.*[\\\/]//;	 # basename of script

our %opts;
getopts('d:', \%opts);  # call getopts BEFORE using @ARGV
our $DIAG = $opts{d} // 1; # default for diag msgs

# ------------------------------------------------------------
# Usage message if no args
# ------------------------------------------------------------
if (@ARGV == 0) {

	warn "\n  Missing parameter(s)\n";

	warn << "DONE";

Usage: $bname [options] <xmlfile(s) or wildcarded xmlfile(s)>

	 PROPAGATE CORRECT awards in XML-file from ACBL Live-for-clubs website to: 
	 	1. my local archive drive
	 	2. my MySQL ResultsDB
	 	3. our club website

	-	For each event and each section of the club game described by the XML Usebio file, 
		create a new TXT file.

	-	Execute an ACBLmerge.pl command to produce results from each section

	-	Upload the new .TXT, .HTM, _iPhone.HTM, & .json file to the club website.

	-	UPDATE the 'players' table in my MySQL database for this game.

Options:
  -d <num>	Debug level 0:2

Examples:
  $bname *.xml
  $bname *\*.xml
  $bname 260721A.xml -d 2

DONE

	exit(-1);
}
my ($xmlfileCnt, $scnCnt);
my $starttime = time();

# ------------------------------------------------------------
# Accept wildcarded or accept explicit filenames - use '/'
# instead of '\' on the command line.
# ------------------------------------------------------------
my @xmlfiles = glob("@ARGV");

# where my Perl scripts live
my $ps = "H:/Documents/bridge/BridgeDB/Perlscripts";
	
# ------------------------------------------------------------
# Main loop: process each xml file
# ------------------------------------------------------------
# get ftp & db credentials from $ps/config.pl

die "Environment variable ps is not set\n"
	unless defined $ENV{ps} && length $ENV{ps};

my $config_file = "$ENV{ps}/config.pl";

my $config = do $config_file;

die "Could not read $config_file: $@" if $@;
die "Could not read $config_file: $!" unless defined $config;

my $ftphost  = $config->{ftp_host};
my $ftpuname = $config->{ftp_user};
my $ftppwd   = $config->{ftp_pass};

# Old FTP Perllib does not support lcd cmd!

my $ftp = MyFTP->new({Host  => "$ftphost",
											Debug => 0,}) or die "Can't connect: $@\n";
$ftp->login($ftpuname, $ftppwd) or die "Couldn't login\n";
$ftp->binary(); # necessary for ACx, BWS files


XMLLoop: foreach my $xmlfile (@xmlfiles) {
$xmlfileCnt++;
	my %gm; # moved here so we get a fresh struct for each xml game-file

	# 1. Identify basename + section (long or short filename)
	my $fullxml = abs_path($xmlfile);
	my ($basename, $srcpath, $ext) = fileparse($fullxml, qr/\.xml$/);
	# print "fileparse returned XML basename=$basename srcpath=$srcpath\n";

	# Derive correct basename from two possible xml filename formats:
	# 1705698508-cjmEQoXCoj@240119.ACM.xml
	# 	or
	# 260714A.xml
	my ($gmid, $yyyy, $yy, $mm, $MAE);
	if ($basename =~ /\@(\d{6})\.AC([A-Z])/i) {
		$gmid = $1;
		$MAE  = uc($2);
	}
	elsif ($basename =~ /(\d{6})([A-Z])/i) {
		$gmid = $1;
		$MAE  = uc($2);
	} else {
		warn "XML file $xmlfile has unexpected format\n";
	}
	$yy   = substr($gmid,0,2);
	$yyyy = 20 . $yy;
	$mm   = substr($gmid,2,2);

	# server club dirs
	my $CVdir  = "/public_html/game_scores/Corvallis_results/$yyyy/$mm" ; 
	my $NDdir  = "/public_html/game_scores/NewDeal_results/$yyyy/$mm" ; 
	my $ALdir  = "/public_html/game_scores/Albany_results/$yyyy/$mm" ;

	# local club dirs
	my $lCVdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Corvallis_results/$yyyy/$mm/";
	my $lNDdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/NewDeal_results/$yyyy/$mm/";
	my $lALdir = "/Documents/bridge/albanycorvallisbridgeclub.org/game_scores/Albany_results/$yyyy/$mm/";

	my (%lclubdir, %rclubdir);
	# local dirs
	$lclubdir{Corvallis} = $lCVdir;
	$lclubdir{Albany} 	 = $lALdir;
	# remote dirs
	$rclubdir{Corvallis} = $CVdir;
	$rclubdir{Albany} 	 = $ALdir;

	my ($gameid, $clubresultsdir);
	$gameid = $gmid . $MAE;
	($clubresultsdir) = $srcpath =~ m{game_scores[/\\]+(.*?)_results}i;
	#print "\n\n======================\n\tGameid= $gameid, club= $clubresultsdir\n";
	diag (1, "\n\n======================\n\tGameid= $gameid, club= $clubresultsdir\n");
	$gm{gameid} = $gameid;
	$gm{MAE} 		= $MAE;
	$gm{clubresultsdir} 	= $clubresultsdir;

	# switch from Win "\" to Perl "/" for file path specifiers
	$srcpath =~ s|\\|/|g;
	$gm{srcpath} 	= $srcpath;
	
	$gm{flags}{has_gm}  = 0;
	$gm{flags}{has_HR}  = 0;
	$gm{flags}{has_pdf} = 0;
	$gm{flags}{has_BWS} = 0;
	$gm{flags}{has_TXT} = 0;
	
	# List the remote files from this game.  
	# Traverse the list, and ftp->get the ones you're missing or which are newer than local copy.
	
	$ftp->cwd($rclubdir{$clubresultsdir}) or die "\t\tCouldn't change to server directory $rclubdir{$clubresultsdir}\n";
	$ftp->lcd($lclubdir{$clubresultsdir}) or die "\t\tCouldn't change to local directory $lclubdir{$clubresultsdir}$!\n";

	# save list of $gmid files from server
	my @serverFileList = grep { /^$gmid/i } $ftp->ls() or 
		warn "\t\tCan't get list of $gmid files from $rclubdir{$clubresultsdir}: $!\n";

	#print "\n\t=== \tProcessing game $gameid ===\n";
	diag (1, "\n\t=== \tProcessing game $gameid ===\n");

	# This logic assumes that if there are no files on the server from this game, then there 
	# are no local files either.
	if ( ! @serverFileList ) { # got no files

		#print "\tFound no $clubresultsdir $gmid files on club website\n";
		diag (1, "\tFound no $clubresultsdir $gmid files on club website\n");
		warn "Cannot proceed to propagate XML award content due to absence of matching local TXT file";
		next;  # can't update TXT file you don't have yet, nor run ACBLmerge w/o .ACA, .BWS etc.

	}
	# Get missing ones, or newer ones if our local version is older

	foreach my $gmidFile (@serverFileList) {
		next if ($gmidFile =~ /HTM$/i) ; # unneeded file- gonna make a new version
		next if ($gmidFile =~ /json$/i) ; # unneeded file- gonna make a new version
		next if ($gmidFile =~ /plus/i) ; # unneeded file- gonna make a new version
		next if ($gmidFile =~ /DCR/i) ; # unneeded file
		# next if ($gmidFile =~ /TXT/i) ; # don't overwrite the local TXT file(s) 
																		# unless we don't have 'em.  Do that next.

		my $gmref = \%gm;
		my $status = getNewer ($gmref, $gmidFile); # copy from server, or update if server newer  
	}
	my $scn;

	# next if ! $gm{flags}{has_gm}; # get next xml file since we can't do anything w/o the .ACA game file 
	
	###########################################################################
	###
	#  Take inventory of the input files, and populate %gm and set 'has_xx'
	#  flags. Bail if missing crucial files.
	###
	###########################################################################

	my @localFiles = glob("$srcpath$gmid*");

	foreach my $lFile (@localFiles) {
		if ($lFile =~ /$gmid\.AC$MAE$/i )	{ # got local gm file? 
			$gm{files}{gm} 			= $lFile;
			$gm{flags}{has_gm} 	= 1;

		} 
		elsif ( $lFile =~ /$gameid\.pbn|dup|bri$/i ) { # got local HR file? 
			$gm{files}{HR} 			= $lFile;
			$gm{flags}{has_HR} 	= 1;

		} 
		elsif ( $lFile =~ /$gameid\.pdf$/i ) { # got local pdf file?
			$gm{files}{pdf} 		= $lFile;
			$gm{flags}{has_pdf} = 1;

		} 
		elsif ( $lFile =~ /$gameid\.BWS$/i ) { # got local BWS file?
			$gm{files}{BWS} 		= $lFile;
			$gm{flags}{has_BWS} = 1;

		} 
		elsif ( $lFile =~ /$gameid(\w+)\.TXT$/i ) { # got local TXT file?
			$scn = $1; # only input file with scn in filename
			$gm{sections}{$scn}{TXT} 	= $lFile; # unique storage from other input files
			$gm{flags}{has_TXT} 			= 1;
		}
	}

	if (! $gm{flags}{has_gm} || ! $gm{flags}{has_TXT} ) { # get next xml file 
											# since we can't do anything w/o the .ACA or .TXT
		#print "Cannot process $xmlfile without a .ACA game file and a .TXT file\n";
		diag (1, "Cannot process $xmlfile without a .ACA game file and a .TXT file\n");
		next ;
	}




	###########################################################################
	###
	#  1)	Call ACBLAwardUpdater.pl to modify existing TXT file(s) with correct 
	#  		awards.  N.B. there is one TXT file ->per section<-  You don't need to
	#  		know the section name, only that there is 1 per section in play.  
	###
	###########################################################################

	#print "\nCorrecting Award for game $gameid\n";
	diag (1, "\nCorrecting Award for game $gameid\n");
	my $Updater_exit = run_script("perl $ps/ACBLAwardUpdater.pl $fullxml");

	if ($Updater_exit) {
		diag (1, "ACBLAwardUpdater command failed. $Updater_exit $!\n");
		if ($Updater_exit == 2) {
			diag (1, "\tempty .TXT file\n");
			next XMLLoop;
		} elsif ($Updater_exit == 3) { 
			diag (1, "\trescored game\n");
			next XMLLoop;
		} else { # must be exit 4: not PAIRS, not TEAMS.  HSpairs?
			diag (1, "\tprobably found HStyle pairs.  Continuing\n");
		}
	}
	#print "=== Finished ACBLAwardUpdater for game $gameid$scn\n";
	diag (1, "=== Finished ACBLAwardUpdater for game $gameid$scn\n");

	# next unless $Updater_exit;   # next if updater failed

	###########################################################################
	###
	#  		Create -->SECTION SPECIFIC<-- $gm{sections}{$scn}{TXT} file(s) 
	#  		pointing to each new, CORRECTED TXT file(s).
	###
	###########################################################################
	my @newtxtlist = glob("$srcpath/Corrected/${gameid}*.TXT");

	foreach my $corrtxt (@newtxtlist) {
		(my $scn) = $corrtxt =~ /$gameid(\w+)\.TXT/ ; # A,B or AB, DD, FF 
		$gm{sections}{$scn}{TXT} = $corrtxt; # full path, corrected TXT
	}

	#####################################################
	#
	#     Open DB handle in preparation of coming queries
	#			in several subs after each merge cmd.
	#
	#####################################################
	# get ftp & db credentials from $ps/config.pl

	die "Environment variable ps is not set\n"
		unless defined $ENV{ps} && length $ENV{ps};

	my $config_file = "$ENV{ps}/config.pl";

	my $config = do $config_file;

	die "Could not read $config_file: $@" if $@;
	die "Could not read $config_file: $!" unless defined $config;

	my $name 		 = $config->{db_name};
	my $host 		 = $config->{db_host};
	my $username = $config->{db_user};
	my $password = $config->{db_pass};

	use DBI;
	my $dbh =
	DBI->connect(
		"dbi:mysql:database=$name;host=$host:3306", 
		$username, $password,  
		{ AutoCommit => 1, RaiseError => 1, PrintError => 0, mysql_ssl  => 1 }
	) or die "Can't uonnect to db: $DBI::errstr";

	####################################################################
	###
	#  2)	Call ACBLmerge.pl for each section's TXT file:
	#  	  creates new HTM, JSON & iPhone HTM files with correct awards.
	#  	  Upload only the <new> files to the club website.
	###
	####################################################################
	
	foreach my $scn (sort keys %{ $gm{sections} } ) {
		$scnCnt++;

		print "Section $scn corrected TXT file: $gm{sections}{$scn}{TXT}";
		# Bail if there is no >CORRECTED< TXT file - like for HSpairs
		next if $gm{sections}{$scn}{TXT} !~ /corrected/i ;

		#print "\n=== Running ACBLmerge for game $gameid$scn\n";
		diag (1, "\n=== Running ACBLmerge for game $gameid$scn\n");
		my ($merge_cmd, $gmref) = build_ACBLmerge_cmd($srcpath, $gameid, $scn, \%gm );
		%gm = %$gmref;

		my $merge_exit = run_script($merge_cmd);
		if ($merge_exit) {
			warn "ACBLmerge command failed. $merge_exit $!\n";
			next XMLLoop;
		}
		#print "=== Finished ACBLmerge for game $gameid$scn\n";
		diag (1, "=== Finished ACBLmerge for game $gameid$scn\n");

		#######################################################
		#
		#  3) Update MySQL db players table from each json file
		#
		#######################################################
		
		# Determine JSON filename
		my $txtfile 	 = $gm{sections}{$scn}{TXT};
		(my $jsonfile = $txtfile) =~ s/txt/json/i ;
		$gm{sections}{$scn}{json} = $jsonfile;

		my $gameScn = $gameid . $scn ;
		my $clubDB = $gm{clubDB};
		#print "\n=== Updating MySQL DB for game $gameScn club $clubDB\n";
		diag (1, "\n=== Updating MySQL DB for game $gameScn club $clubDB\n");

		# detect suspicious duplicated entries in 'events' table - DANGER DANGER
		my $event_count = game_exists_in_mysql($dbh, $gameScn, $clubDB);

		if ($event_count == 1) { # normal updating an existing game

			#print "\tRemoving 'players' table from $gameScn\n";
			diag (1, "\tRemoving 'players' table from $gameScn\n");
			delete_players($dbh, $gameScn, $clubDB);

			#print "\tUpdating 'players' table \n";
			diag (1, "\tUpdating 'players' table \n");
			run_script("perl $ps/UpdateDBole.pl -t players $jsonfile");

		} elsif ($event_count == 0)  { # game not yet uploaded to DB

			#print "\tUpdating all $clubDB $gameScn tables \n";
			diag (1, "\tUpdating all $clubDB $gameScn tables \n");
			run_script("perl $ps/UpdateDBole.pl $jsonfile");

		} elsif ($event_count > 1)  { # game has redundant entries for this gameScn!!

			#print "\tRemoving redundant entries in all tables for $gameScn \n";
			diag (1, "\tRemoving redundant entries in all tables for $gameScn \n");
			my $tblcntref = delete_all_tables($dbh, $gameScn, $clubDB);

			#print "\tUpdating all $clubDB $gameScn tables \n";
			diag (1, "\tUpdating all $clubDB $gameScn tables \n");
			run_script("perl $ps/UpdateDBole.pl $jsonfile");

		}
		#print "\n=== Finished Updating MySQL DB\n";
		diag (1, "\n=== Finished Updating MySQL DB\n");

		##################################################################################
		#
		#  4) Update server with updated .TXT, .HTM, _iPhone.HTM, .json, .xml & plus.pbn 
		#  		files.
		#
		##################################################################################
		my $scnFiles = "$gameid$scn";
		my @CorrFiles = glob("${srcpath}Corrected/${scnFiles}*");

		#print "\n=== Copying new section $scn files from ./Corrected to club website\n";
		diag (1, "\n=== Copying new section $scn files from ./Corrected to club website\n");
		foreach my $lf (@CorrFiles) {
			next if ($lf =~ /log$/);          # don't send the log files
			next if ($lf =~ /$gmid\.AC.$/); 	# no need to send back an unmodifed file
			next if ($lf =~ /$gameid\.BWS$/); # no need to send back an unmodifed file
			next if ($lf =~ /$gameid\.pdf$/); # no need to send back an unmodifed file
			next if ($lf =~ /$gameid\.(pbn|dup|bri)$/); # no need to send back an unmodifed file

			if (-s $lf) {
				#print "\tftp Put-ing local file: $lf\n";
				diag (1, "\tftp Put-ing local file: $lf\n");
				$ftp->put($lf)  or warn "\t\t put $lf to server failed: $!\n" ;
			};
		}
		#print "=== Finished copying\n";
		diag (1, "=== Finished copying\n");
	}
}
if ($ftp) { $ftp->quit; } ; # don't close ftp before processing the final xml, you dope

my $endtime = time();
my $delta    = calcDeltaTime($starttime, $endtime) ;
my $rawdelta = $endtime - $starttime;
if ($scnCnt) {
	my $rate = sprintf("%.2f",$rawdelta / $scnCnt);

	#print "\n\t\tProcessed $xmlfileCnt XML files and $scnCnt sections in $delta: $rate s per section\n";
	diag (1, "\n\t\tProcessed $xmlfileCnt XML files and $scnCnt sections in $delta: $rate s per section\n");
}

#########################           The End       ##############################




		####################################
		#                                  #
		#				    Subroutines            #
		#                                  #
		####################################

sub diag {
	my ($level, $msg) = @_;
	return if $level > $DIAG;
	# print "$msg\n";
	print "$msg"; # omit \n
}

sub getNewer {
	my ($gmref, $rfile) = @_ ; # do I have a copy of this remote file? Is it up-to-date?

	my %gm 			= %$gmref;
	my $srcpath = $gm{srcpath};
	my $club 		= $gm{clubresultsdir};

	unless (-s "$srcpath$rfile") {
		#print "\t\t$rfile missing - get'ting remote version\n";
		diag (1, "\t\t$rfile missing - get'ting remote version\n");
		$ftp->get($rfile);
		return "Added";
	}
	# Don't get a newer TXT file.
	if ($rfile =~ /TXT$/i) {
		#print "\tFound $club local file $rfile - not updating\n";
		diag (1, "\tFound $club local file $rfile - not updating\n");
		return 'Not updated' if ($rfile =~ /TXT$/i);
	}

	# if mine older than server, get new version from server - maybe late score change
	my $lfile = "$srcpath$rfile";

	#print "\tFound $club local file $rfile\n";
	diag (1, "\tFound $club local file $rfile\n");
	my ($localmtime) = (stat ($lfile))[9] ;
	my $servermtime  = $ftp->mdtm($rfile) or 
		warn "\t\tCan't get mtime of $rfile from server: $!\n";
	if ($localmtime < $servermtime) {
		my $delta    = calcDeltaTime($localmtime, $servermtime) ;
		#print "\t\tremote $club file $rfile is newer than local version by $delta. Fetching newer\n";
		diag (1, "\t\tremote $club file $rfile is newer than local version by $delta. Fetching newer\n");
		$ftp->get($rfile) or 
			warn "\t\tFetch $rfile from server failed: $!\n" ;
		return "Updated";
	}

	return;
}

sub run_script {
    my ($cmd) = @_;

		my $startdate = scalar localtime;
		my $starttime = time();
		#print "\n\t=== Running: $cmd at $startdate ===\n";
		diag (1, "\n\t=== Running: $cmd at $startdate ===\n");

    system("$cmd");
    my $exit = $? >> 8;
		#print "\t=== Exit code: $exit ===\n";
		diag (1, "\t=== Exit code: $exit ===\n");

		my $enddate = scalar localtime;
		my $endtime = time();
		my $delta    = $endtime - $starttime ;
		#print "\n\t=== Finished running: at $enddate after $delta sec ===\n";
    diag (1, "\n\t=== Finished running: at $enddate after $delta sec ===\n");

		return $exit ;
}

sub game_exists_in_mysql {
  my ($dbh, $gameScn, $clubDB) = @_;

  my $sql = q{
	SELECT COUNT(*) FROM events WHERE GameId = ? AND club LIKE ?
  };

	my $clubsql 	= $clubDB . "%"; # so we can use "LIKE"
  my $sth = $dbh->prepare($sql);
	$sth->execute($gameScn, $clubsql);

  my ($count) = $sth->fetchrow_array;
	#print "\tFound $count $gameScn event(s)\n";
	diag (1, "\tFound $count $gameScn event(s)\n");

  return $count ;
}

sub delete_players {
  my ($dbh, $gameScn, $clubDB) = @_;

	# !! Be sure to specify $gameid + $scn in the GameId to delete from!

  my $sql = q{
		DELETE FROM players WHERE GameId = ? AND club LIKE ?
  };

	my $clubsql 	= $clubDB . "%"; # so we can use "club LIKE"
  my $sth = $dbh->prepare($sql);
	my $count = $sth->execute($gameScn, $clubsql)
    or warn "DELETE failed: " . $sth->errstr;

	#print "\tDeleted $count rows FROM GameId $gameScn players table\n";
 	diag (1, "\tDeleted $count rows FROM GameId $gameScn players table\n");

  return $count ;
}

sub delete_all_tables {
  my ($dbh, $gameScn, $clubDB) = @_;

	my @tables = qw(events players results handsdd);
	my %tblcnt;

	for my $table (@tables) {

    my $sql = "DELETE FROM $table WHERE GameId = ? AND club LIKE ?";

		my $clubsql 	= $clubDB . "%"; # so we can use "club LIKE"
    my $sth = $dbh->prepare($sql);
    my $count = $sth->execute($gameScn, $clubsql)
			or warn "DELETE failed: " . $sth->errstr;

		#print "\tDeleted $count rows FROM GameId $gameScn $table table\n";
		diag (1, "\tDeleted $count rows FROM GameId $gameScn $table table\n");

    my $rows = $sth->rows;

		$tblcnt{$table} = $rows;
	}

  return \%tblcnt;
}

sub gleanTXTf {
	my ($gmref, $scn) = @_;

	my  %gm = %$gmref;
	my  $txtfile = $gm{sections}{$scn}{TXT};

	open my $fh, '<', $txtfile or die "$txtfile: $!\n";
	while (my $line = <$fh>) {
		if ($line =~ /EVENT>(.*?)\s*\|/ ) { # defeat greedy match for '|'
			$gm{sections}{$scn}{event} = $1;
			$gm{sections}{$scn}{event} =~ s/\s+$//g ;
		}
		if ($line =~ /DATE>(\D+\s+\d+,\s+\d{4})\s+\|/) {
			$gm{date} = $1;
			$gm{date} =~ s/\s+$//g ;
		}
		if ($line =~ /\|MP LIMITS>(.*?)\// ) {# defeat greedy match 
			$gm{sections}{$scn}{maxStrat} = $1; # for modifying event 
		}
		if ($line =~ /\|CLUB>(.*?)\s*$/ ) {
			$gm{clubDB} = $1; # for DB queries to distinguish 'Corvallis Dup' from 'Corvallis New Deal'
		}
		if ($line =~ /^(TEAMS|PAIRS)/ ) {
			$gm{sections}{$scn}{pairsTeams} = $1; # for setting $hasBWS
			last; # got everything we need
		}
	}
	close $fh ;
	return \%gm;
}

sub build_ACBLmerge_cmd {
	my ($srcpath, $gameid, $scn, $gmref) = @_;

	my %gm 	= %$gmref;
	my $txtfile 	= $gm{sections}{$scn}{TXT};
	my @scnlist 	= sort keys % {$gm{sections} };
	my $nsections = scalar @scnlist ;
	my $gmid  		= substr($gameid,0,6);
	my $MAE   		= uc( substr($gameid,-1,1) );

	my ($ihf0name, $ihfname, $ihf0, $ihf);
	my $ihfpath = "H:/Documents/bridge/albanycorvallisbridgeclub.org/ihftmp";
	# -ih file prep
	my $scn0master= "C:/ACBLmerge/HTM_Files/SECTION0MASTER.HTM";
	my $scnAmaster= "C:/ACBLmerge/HTM_Files/SECTIONAMASTER.HTM";

######################################################################################
# 	Details for creating the ACBLmerge command:
# 	- examine the .TXT file to see if it's a team game.  If so, don't look for the BWS.  
# 	- If an HR is found, include it with the -h option, and the pdf with the -pdf argument.  
# 		- If PDF not found, note it, so that a pdf can be created.  
# 	- Determine if this is a multi-section game - if so, create & use -ih arguments to
# 		insert links which allow movement between sections.  
# 	- For single section games, create and use the -ih master0 file, 
#
# 	- In the -ih header file, substitue the string following "EVENT>" in the .TXT 
# 		results file for the string "EEEEEE" in the -ih file, (lak dis)   
#
# 		-ih file: <font size=5>EEEEEE</font size> 
# 		TXT file: EVENT>Tuesday Afternoon Pairs  |  
#                     ^^^^^^^^^^^^^^^^^^^^^^^
#
# 		subst the string following "DATE>" (twice) for the string "DDDDDD" in the -ih file, 
# 		(lak dis)
# 		<title>DDDDDD Game Result</title>
# 		<font size=5>DDDDDD Game Result</font size>
# 		DATE>->December 7, 2021  |
#            ^^^^^^^^^^^^^^^^
#
# 	- For multi-section games, substitute the other section's HTM for "AAAAAA" 
# 		in file SECTIONAMASTER.HTM
#
######################################################################################

	$gmref = gleanTXTf($gmref, $scn);
	%gm 	 = %$gmref;
	$gm{flags}{has_BWS} = 0 if ($gm{sections}{$scn}{pairsTeams} eq 'TEAMS');

	my ($maxStrat, $event, $date); 
	if ($nsections == 1) {

		open SCN0M, "$scn0master" or die "$scn0master: $!\n";
		my @scn0 = <SCN0M>; # get all lines
		my $scn0content = join '', @scn0;
		close SCN0M; 

		$ihf0name = "$ihfpath/$gmid$MAE" . "_ihSCN0.HTM" ;
		open IHF0, ">$ihf0name" or die "$ihf0name $!\n" ;
		$ihf0 		= $scn0content; 

		$maxStrat = $gm{sections}{$scn}{maxStrat}; 
		$event	 = $gm{sections}{$scn}{event}; 
		$date	 = $gm{date}; 
		$ihf0 		 =~ s/EEEEEE/$event/;
		$ihf0 		 =~ s/DDDDDD/$date/g;
		print IHF0 "$ihf0";
		close IHF0;
		# print "\t section=$scn rf:$gm{sections}{$scn}{TXT} event=$gm{sections}{$scn}{event} date=$gm{date} maxStrat=$maxStrat P/T=$gm{sections}{$scn}{pairsTeams}\n$ihf0\n\n"; # debug

	} else { # 2 sections; must comprehend other section

		my $otherscn = $scn eq $scnlist[0] ? 
													 $scnlist[1] : 
													 $scnlist[0];
		my $otherscnHTMf = $scn eq $scnlist[0] ? 
											 $gameid.$scnlist[1] . ".HTM" :
											 $gameid.$scnlist[0] . ".HTM" ;

		open SCNAM, "$scnAmaster" or die "$scnAmaster: $!\n";
		my @scnA = <SCNAM>;
		my $scnAcontent = join '', @scnA;
		close SCNAM;

		$ihfname = "$ihfpath/$gmid$MAE" . "_ihSCN".$scn.".HTM" ;
		open IHF, ">$ihfname" or die "$ihfname $!\n" ;
		$ihf 		 = $scnAcontent;

		$maxStrat = $gm{sections}{$scn}{maxStrat}; 
		$event		= $gm{sections}{$scn}{event}; 
		$date		  = $gm{date}; 
		if ($maxStrat ne "None") { 
			$event =~ s/open/0-$maxStrat/i;
		}
		$ihf =~ s/EEEEEE/$event/;
		$ihf =~ s/DDDDDD/$date/g;
		$ihf =~ s/SECTION A/SECTION $scn/;
		$ihf =~ s/Section B/Section $otherscn/ ;
		$ihf =~ s/BBBBBB/$otherscnHTMf/ ;
		print IHF "$ihf";
		close IHF;
		#print "\t section=$scn rf:$gm{sections}{$scn}{TXT} event=$gm{sections}{$scn}{event} date=$gm{date} maxStrat=$maxStrat P/T=$gm{sections}{$scn}{pairsTeams}\n$ihf\n\n"; # debug
	}

	(my $outfile = $txtfile) 			=~ s/txt/HTM/i;
	(my $jsonfile = $txtfile) 		=~ s/txt/json/i ;
	$gm{sections}{$scn}{HTM} 			= $outfile ;
	$gm{sections}{$scn}{json} 		= $jsonfile;
	($gm{sections}{$scn}{iPhone}  = $gm{sections}{$scn}{HTM}) =~ s/\.HTM$/_iPhone.HTM/i ;
	($gm{sections}{$scn}{plus}    = $gm{sections}{$scn}{HTM}) =~ s/\.pbn$/plus.pbn/i ;
	my $ACAfile 									= $gm{files}{gm} // '';
	if (! $ACAfile) {
		#print "!!! Warning: ACx score file not found!!!\n";
		diag (1, "!!! Warning: ACx score file not found!!!\n");
	}

	my $exe  = "C:/ACBLmerge/ACBLmerge.pl ";
	my $opts = "-fs -tm -as -w -v -dd ";

	my $cmd  = "perl $exe$opts" ; 
	$cmd .= " -r $txtfile" ;
	if ($gm{sections}{$scn}{pairsTeams} eq 'PAIRS') {
		$cmd .= " -iphone" ;
	}
	$cmd .= " -mp   $gm{files}{gm}";
	$cmd .= " -o    $outfile"; # force .HTM
	$cmd .= " -dm   $jsonfile";
	$cmd .= " -b    $gm{files}{BWS}" if $gm{flags}{has_BWS};
	$cmd .= " -h    $gm{files}{HR}"  if $gm{flags}{has_HR};
	$cmd .= " -pdf  $gm{files}{pdf}" if $gm{flags}{has_pdf};
	if ($nsections == 1) {
		$cmd .= " -ih $ihf0name";
#		$cmd .= "\ndel $ihf0name";
	} else {
		$cmd .= " -ih $ihfname"; 
#		$cmd .= "\ndel $ihfname";
	}
	return ($cmd, $gmref);
}

sub calcDeltaTime { # display the time difference between 2 file dates
	my ($localmtime, $servermtime) = @_ ;

	die "Incorrect arguments localmtime=$localmtime servermtime=$servermtime provided to calcDeltaTime\n" 
		if ($localmtime <=0 or $servermtime<=0) ;

# print "localmtime: ",scalar(localtime($localmtime))," servermtime: ",scalar(localtime($servermtime)),"\n";
	my $deltaTime = $servermtime - $localmtime ;
	my $seconds   = $deltaTime % 60  // '';
	$deltaTime    = ($deltaTime - $seconds) / 60;
	my $minutes   = $deltaTime % 60  // '' ;
	$deltaTime    = ($deltaTime - $minutes) / 60;
	my $hours     = $deltaTime % 24  // '';
	$deltaTime    = ($deltaTime - $hours) / 24;
	my $days      = $deltaTime % 7   // '';
	my $weeks     = ($deltaTime - $days) / 7  // '';

	$seconds   = sprintf("%02d", $seconds) ;
	$minutes   = sprintf("%02d", $minutes) ;
	$hours     = sprintf("%02d", $hours) ;
	
	my $delta  = $weeks > 0 ? "$weeks weeks," : "";
	$delta    .= $days > 0 ? " $days days, " : "";
	$delta    .= "$hours:$minutes:" . ":$seconds" ;
	# because $minutes:: is a package variable.  Of course it is.

	return $delta ;
}


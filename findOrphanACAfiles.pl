#!/usr/bin/perl -w
#
# Build a bat script to execute ACBLmerge.pl for a large sample.
# Capture STDERR in an error file, and look for issues.  
#
# Use it lak dis, from, say \ACBLSCOR\GAMEFILE (but anywhere on the C:
# drive will work): BuildRegressionTestScriptForACBLmerge.pl
# >ACBLmerge_regression.bat 2>msgs.txt
#
# There are many output files from ACBLmerge, so it's difficult to
# decide how to evaluate success or failure when running it.  Good luck.
# In any case, the output files are directed to:
# G:\Documents\Bridge\albanycorvallisbridgeclub.org\game_scores\regression\...
# so look in there to search for duplicate files in \game_scores\.
#
# The list of files to process is derived from the list of
# .bri/.pbn/.dup hand record files, since, if there is a game without
# one, ACBLmerge will complain. So use the -q modifier.

my $home  =
"G:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores";
# "G:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\regression";

chdir $home or die "Can't cd to $home: $!\n";

foreach my $clubres ('results','Corvallis_results','Albany_results','NewDeal_results') {
	foreach my $year (2010..2021) {
		next if $year < 2018 and $clubres =~ /_results/;
		next if $year > 2017 and $clubres eq 'results';
		foreach my $mo (1..12) {

		# next unless ($clubres eq 'results' and $year == 2015 and $mo ==3); # limit the sample for debug

			my $month = sprintf "%02u", $mo;
			my $path = $clubres . "\\" . "$year"."\\"."$month";
		
#			print "globbing $path\\\*.BWS\n";

			my (@acfiles, @jsonfile, $MAE, $js2look4) ;

			@acfiles   = glob ("$path\\*.{ACA,ACE,ACM}") ;
			next if (! (@acfiles) );

			foreach my $acf (@acfiles) {
				($acfbase, $MAE) = $acf =~ /.*\\(\d{6})\.AC([MAE])$/ ;
				# print "\tacfbase: $acfbase\nacf: $acf\n" ;
				$js2look4	= $acfbase . $MAE ;
				@jsonfiles = glob ("$path\\$js2look4*.json") ;
				print STDERR 
					"missing json file $js2look4\*.json for gamefile $acf\n\tMaybe run DAP? \n" 
					if (! (@jsonfiles ) );

				$txtf2look4	= $acfbase . $MAE ;
				@txtfiles = glob ("$path\\$txtf2look4*.txt") ;
				print STDERR 
					"missing TXT file $txtf2look4\*.txt for gamefile $acf\n\tMaybe run rg? \n" 
					if (! (@txtfiles ) );
			}

		}
	}
}

exit ;

# print join ("\n",sort @handfiles), "\n";

# Now take all of these .bri/.pbn/.dup files and build a merge command for each
# one, constructing the associated req'd filenames, then checking that all of
# the auxiliary files exist.  
# Create a parallel dir structure called regression for the output files so 
# that we don't overwrite existing files.
#
# From each hand record file, build an ACBLmerge 
# call like this prototypical ACBLmerge command:
# \ACBLmerge\ACBLmerge.pl -tm -dd -iphone -as -w -mp -p -q
#     -fs 2018\02\180206.ACE 
#     -r 2018\02\180206EA.TXT 
#     -h C:\DMPRO\Corvallis\180206E.BRI
#     -b 2018\02\180206E.BWS 
#     -pdf 180206E.PDF
#     -o 2018\02\180206EA.HTM
#     -dm \Users\Rick\Documents\BridgeDB\Corvallis\180206EA.json
#
# Redirect the output of this script to a bat file, then copy it to the
# C: drive (so that when you execute it, ACBLmerge.pl can find its
# include files).
# (Be sure you have turned off all of the extraneous
# print statements before saving the output as a .bat file.)


	my %GameIds  ;        # define these OUTSIDE the loop so they retain
	my $thismonth ;       # their values as you traverse the $handf loop
	my $lastmonth = '0' ;

	open RG,">runrg.bat" or die "runrg.bat: $!\n";
	
	foreach my $handf (@handfiles) {

		# limit the sample for debug
		# next unless ($handf =~ /101\d\d\d/) ;

		# my $gameid ;
		# $_ = $handf ;
		my ($gameid) = $handf =~ /.*(\d{6}[maeMAE])\.*/;
		next if ! defined $gameid ; # filter oddball names like 101208n.bri !
		$gameid = uc $gameid ;

		$thismonth = substr ($gameid,2,2) ; 
		# give your memory manager a break - clear the keys of %GameIds each month
		%GameIds = () if $thismonth ne $lastmonth;

		# print STDERR ("handf: $handf\tkey $gameid exist? ",
		# 	exists $GameIds{$gameid} ? 'y': 'n', "\n");
		# print STDERR "keys: ",join (' ', keys %GameIds ), "\n";

		next if (exists $GameIds{$gameid} ); # next if a duplicate hand record,
																	       # like 100903E.bri & 100903E.pbn
		$GameIds{$gameid} = '' ; # not a duplicate game (so far), value not needed

		# print STDERR "Deriving files from $handf lastmonth:$lastmonth thismonth:$thismonth\n";
		my ($basename, $MAE, $path) ;
		my ($resf, $pdff, $gamef, $bwsf) ;
			
		# $_ = $handf;
		($path, $basename, $MAE) = $handf =~ /(.*)(\d{6})([maeMAE])\.*/;

		$MAE = uc $MAE;

		# restore "\\" for path for windows
		$path =~ s/\//\/\//g;
		my $prepath = "G:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\";
		my $searchpath = $prepath . $path ;
		my $regrsearchpath = $prepath . "regression\\" . $path ;

		# search for the input files from the searchpath
		#   required:
		# had to copy the results files to the regression dir structure so
		# that ACBLmerge could auto-create the .htm files as opposed to me
		# trying to specify the $outf filename.  This means that if the -o 
		# arg has no parameter following it, its name is derived from the
		# resf filename(s).  Which means it will reside in the .\regression
		# hierarchy. I hope.
		my @resf  = glob ("$regrsearchpath$basename$MAE*.TXT") ;
		my @gamef = glob ("$searchpath$basename.AC$MAE") ;
		#   optional:
		my @bwsf  = glob ("$searchpath$basename$MAE.BWS") ;
		my @pdff  = glob ("$searchpath$basename$MAE.pdf") ;

		# test for nonexistent/zero length input files
		if ( ! (@resf) ) {
			print STDERR "missing results file $searchpath\\regression\\$basename$MAE\?\.txt  Maybe run rg.pl? \n";
			if (@gamef) { # if no results file, offer to run rg.pl to make one
							      # but only if a corresponding game file exists
				$gamef = (@gamef)[0] ;
				print RG "C:\\acblmerge\\rg.pl $gamef\n" if (-s $gamef);
			}
			next ; # skip since this is a required file
		}
		# multiple .ACA .ACB ... files may exist
		if ( ! (@gamef) ) { 
			print STDERR "missing game file $path$basename\.AC$MAE\n" ;
			next ; # required file
		} else {
			$gamef = (@gamef)[0];
			# print "\tgamef: $gamef\n";
		}
		if ( ! (@bwsf) ) {
			print STDERR "bws $path$basename$MAE\.BWS not found - continuing\n" ;
		} else {
			$bwsf = (@bwsf)[0];
			# print "\tbwsf: $bwsf\n";
		}
		if ( ! (@pdff) ) {
			print STDERR "pdf $path$basename$MAE\.pdf not found - continuing\n" ;
		} else {
			$pdff = (@pdff)[0];
			# print "\tpdff: $pdff\n";
		}

		# prepend the path for the input files
		$handf = $prepath . $handf ;
		# $resf  = $prepath . $resf  ;
		# $gamef = $prepath . $gamef ;
		# $pdff  = $prepath . $pdff  if (defined $pdff) ;
		# $bwsf  = $prepath . $bwsf  if (defined $bwsf) ;

		# Now build the ACBLmerge.pl command from the files that exist for 
		# this game.  Not all files will be present.  Minimum req'd are .ACA,
		# .txt results file and a hand record.  Otherwise, why run it?
	foreach my $sectionresults (@resf) {
		my $opts = "-tm -dd -iphone -as -w -mp -p -q";
		my $exe  = "C:\\ACBLmerge\\amtry.pl ";
		my $cmd  = "$exe$opts" ; # add input files and output files later
		$cmd .= " -h $handf -r $sectionresults -fs $gamef";
		$cmd .= " -pdf $pdff" if (@pdff);
		$cmd .= " -b $bwsf" if (@bwsf);

		# output files are placed in the 'regression' subdir
		my $outpath = $prepath . "regression\\" . $path ;
		# these are output files
		# my $outf  = "$outpath$basename$MAE" . 'A' . ".HTM" ; # assume always sec A
		my $pbnf  = "$outpath$basename$MAE.pbn" ;
		# derive the json file name
		# my $jsonf = "$outpath$basename$MAE" . 'A' . ".json" ; #   "

		$cmd .= " -o -p $pbnf -dm ";

		print "$cmd \n";
	}

		$lastmonth = substr $gameid,2,2 ; # use this to clear the keys of
																			# %GameId for the next month
	}

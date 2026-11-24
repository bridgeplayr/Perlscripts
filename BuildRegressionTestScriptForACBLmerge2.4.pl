#!/usr/bin/perl -w
#
# To verify that all existing games have htm results which can then be uploaded to the club website,
# look for the supporting files to create the results: BWS & HR and TXT produced by rg.pl.  First
# examine the .TXT file to see if it's a team game.  If so, don't look for the BWS.  If an HR is
# found, include it with the -h option, and the pdf with the -pdf argument.  If PDF not found, note
# it, so that a pdf can be created.  Finally, if no htm is found, then build a bat script to execute
# ACBLmerge.pl for a this game.  Determine if this is a multi-section game - if so, use -ih argument
# to insert the appropritate yymmdddMAEA/B htm header file.  Fortunately for our needs, we have only
# ever had at most 2 sections, so we need to consider only section A & B.  In the -ih master file,
# substitue the string following "EVENT>" in the .TXT results file for the string "EEEEEE" in the
# -ih file, (lak dis)   >>>> EVENT>Tuesday Afternoon Pairs  |  <<<<<
# and subst the date following "DATE>" for the string "DDDDDD" in the -ih file, (lak dis)
# >>>> DATE>December 7, 2021   | <<<<
# For multi-section games, substitute the other section htm filename for either "AAAAAA" or "BBBBBB"
# in file SECTIONBMASTER.HTM or SECTIONAMASTER.HTM, as appropriate.
#
# Capture STDERR in an error file, and look for issues.  
# Use it lak dis, from, say \ACBLSCOR\GAMEFILE (but anywhere on the C: drive will work): 
# findOrphanACAfileswNoHTM.pl > ACBLmerge_orphans.bat 2 > orphans_msgs.txt
#
# There are many output files from ACBLmerge, so it's difficult to decide how to evaluate success or
# failure when running it.  Good luck.  In any case, the output files are directed to:
# H:\Documents\Bridge\albanycorvallisbridgeclub.org\game_scores\regression\...  so look in there to
# compare with equivalent historic files in \game_scores\...
#
# The list of files to process is derived from the list of .ACA,ACE,ACM
# game files.

my $home  =
"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores";
my @GAMEfiles;
chdir $home or die "Can't cd to $home: $!\n";

foreach my $clubres ('results','Corvallis_results','Albany_results','NewDeal_results') {
	foreach my $year (2010..2022) {
		next if $year < 2018 and $clubres =~ /_results/;
		next if $year > 2017 and $clubres eq 'results';
		foreach my $mo (1..12) {

		# debug
		# next unless ($year == 2018 and $mo==12 and $clubres eq 'Corvallis_results'); # limit the sample for debug

			my $month = sprintf "%02u", $mo;
			my $path = $clubres . "\\" . "$year"."\\"."$month";
		
			my @gmfiles  = glob ("$path\\*.{ACA,ACE,ACM,ACB}") ;
			push @GAMEfiles,@gmfiles;

		}
	}
}

	my %GameIds  ;        # define these OUTSIDE the loop so they retain
	my $thismonth = ''  ; # their values as you traverse the $gamef loop
	my $lastmonth = '0' ;

	my $scn0master= "C:\\ACBLmerge\\HTM_Files\\SECTION0MASTER.HTM";
	my $scnAmaster= "C:\\ACBLmerge\\HTM_Files\\SECTIONAMASTER.HTM";
	my $nsections = 0;
	my $straycrap = '';

	open SCN0M, "$scn0master" or die "$scn0master: $!\n";
	open SCNAM, "$scnAmaster" or die "$scnAmaster: $!\n";
	my @scn0 = <SCN0M>; # get all lines
	my $scn0content = join '', @scn0;
	my @scnA = <SCNAM>;
	my $scnAcontent = join '', @scnA;
	close SCN0M; close SCNAM;

	my ($ihf0name); # ih file names 
	my ($ihf0, $ihf);

	open RG,">runrg.bat" or die "runrg.bat: $!\n";
	
foreach my $gamef (sort byGameId @GAMEfiles) {

	($straycrap) = $gamef =~ /\d{6}(\S*)\.AC/ ; # like 180523NoOver.ACA
	next if $straycrap ne '' ;
	print STDERR "\tFinding input files for $gamef\n";

	# limit the sample for debug
	# next unless ($gamef =~ /101\d\d\d/) ;

	my $gameid  ;
			
	my ($srcpath, $basename, $MAE) = $gamef =~ /(.*)(\d{6})\.AC([maebMAEB])$/;

	$gameid = $basename . uc $MAE;
	# restore "//" for srcpath for windows
	$srcpath =~ s/\//\/\//g;

	$thismonth = substr ($gameid,2,2) ; 
	# give your memory manager a break - clear the keys of %GameIds each month
	%GameIds = () if $thismonth ne $lastmonth;

	next if (exists $GameIds{$gameid} ); # next if a duplicate
	$GameIds{$gameid} = '' ; # not a duplicate game (so far), value not needed

	my $prepath = "H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\";
	my $inpath  = $prepath . $srcpath ;
	my $outpath = $prepath . "regression\\" . $srcpath ;
	my %scninfo = ();
	my ($haspdf, $hasBWS, $hashr);
	my @resf = ();
	my %scnhash = ();
	my @scnlist = ();

	# must copy the .TXT results files to the regression dir structure so that ACBLmerge could
	# auto-create the .htm files as opposed to me trying to specify the $outf filename.  This means
	# that if the -o arg has no parameter following it, its name is derived from the resf
	# filename(s).  Which means it will reside in the .\regression hierarchy. I hope.

	@resf = glob ("$outpath$basename$MAE*\.TXT") ; # this/these file(s) drive(s) the output files
	# more than 1 section?  yymmddAA & yymmddAB, e.g.
	if (scalar (@resf) > 1) { # filter lc .txt
		for my $ix (0..$#resf) {
			# print "\texamining element $ix from \@resf = $resf[$ix]\n" if defined $resf[$ix]; 
			# debug since we may have just removed an element
			splice @resf, $ix, 1 if $resf[$ix] =~ /txt/ ;
		}
	}	
	foreach my $rf (@resf) { # find the number of sections
		(my $scn) = $rf =~ /$gameid(\w+)\.TXT/ ; # A,B or AB, DD, FF maybe
		$scnhash{$scn}{'resf'} = $rf if $scn ne '' ;
	}
	$nsections = keys (%scnhash) ;
	@scnlist = sort keys (%scnhash);

	# identify multi-section games
	if (not $nsections) {
		print STDERR "Found no TXT results file for $gamef. Run rg.pl maybe\n";
		print STDERR "missing file $outpath$basename$MAE\?\.TXT\n";
		print RG "C:\\acblmerge\\rg.pl $gamef\n" if (-s $gamef);
		next ; # skip to next gamef since resf is required for ACBLmerge
		# note: multiple .ACA .ACB ... files may exist
	} elsif ($nsections == 1) { # 1 or more sections
		my $scn = $scnlist[0];
		open RESF, "$scnhash{$scn}{'resf'}" or die "$scnhash{$scn}{'resf'}: $!\n";
		while (my $line = <RESF>) {
			if ($line =~ /EVENT>(.*?)\s*\|/) { # defeat greedy match for '|'
				$scninfo{'event'}{$scn} = $1; # for $ihf
				$scninfo{'event'}{$scn} =~ s/\s+$//g ;
			}
			if ($line =~ /DATE>(\D+\s+\d+,\s+\d{4})\s+/) {
				$scninfo{'date'}{$scn} = $1;
				$scninfo{'date'}{$scn} =~ s/\s+$//g ;
				last; # got all we need
			}
		}
		close RESF ;
		#print "\t section=$scn rf:$scnhash{$scn}{'resf'} event=$scninfo{'event'}{$scn} date=$scninfo{'date'}{$scn}\n$scn0content\n\n"; # debug

		$ihf0name = "$outpath$basename$MAE"."_ihSCN0\.HTM" ;
		open IHF0, ">$ihf0name" or die "$ihf0name $!\n" ;
		$ihf0 = $scn0content; 
		$ihf0 =~ s/EEEEEE/$scninfo{'event'}{$scn}/;
		$ihf0 =~ s/DDDDDD/$scninfo{'date'}{$scn}/g;
		print IHF0 "$ihf0";
		close IHF0;

	} else { # 2 or more sections
		# read each resfile, get the info, write its ih file; toast if >2 resfiles
		for my $ix (0..1) { 
			my $scn = $scnlist[$ix];
			open RESF, "$scnhash{$scn}{'resf'}" or die "$scnhash{$scn}{'resf'}: $!\n";
			while (my $line = <RESF>) {
				if ($line =~ /EVENT>(.*?)\s*\|/) { # defeat greedy match for '|'
					$scninfo{'event'}{$scn} = $1; # diff in each $ihf
					$scninfo{'event'}{$scn} =~ s/\s+$//g ;
				}
				if ($line =~ /DATE>(\D+\s+\d+,\s+\d{4})\s+/) {
					$scninfo{'date'}{$scn} = $1;
					$scninfo{'date'}{$scn} =~ s/\s+$//g ;
					last; # got all we need
				}
			}
			close RESF ;

			$scnhash{$scn}{'ihfname'} = "$outpath$basename$MAE"."_ihSCN".$scn."\.HTM" ;
			open IHF, ">$scnhash{$scn}{'ihfname'}" or die "$scnhash{$scn}{'ihfname'} $!\n" ;
			$ihf = $scnAcontent;
			$ihf =~ s/EEEEEE/$scninfo{'event'}{$scn}/;
			$ihf =~ s/DDDDDD/$scninfo{'date'}{$scn}/g;
			$ihf =~ s/SECTION A/SECTION $scn/;
			my $otherscn = $ix == 0 ? $scnlist[1] : $scnlist[0] ;
			$ihf =~ s/Section B/Section $otherscn/ ;
			my $otherscnresf = $ix == 0 ? $gameid.$scnlist[1]."\.HTM" :
																		$gameid.$scnlist[0]."\.HTM" ;
			$ihf =~ s/BBBBBB/$otherscnresf/ ;
			print IHF "$ihf";
			close IHF;
			# print "\t section=$scn rf:$scnhash{$scn}{'resf'} event=$scninfo{'event'}{$scn} date=$scninfo{'date'}{$scn}\n$ihf\n\n"; # debug
		}
	}
	
	my $bwsf = "$inpath$basename$MAE" . ".BWS" ;
	if (! -s $bwsf) {
		#print STDERR "bws $bwsf not found - continuing\n" unless not $hasBWS;
		print STDERR "bws $bwsf not found - bailing\n" unless not $hasBWS;
		# no need to print msg if we already found this was a team or homestyle game
		$hasBWS = 0;

		# bailing for special Regression for pairs only with BWS files case for ACBLmerge2.4RWG.pl
		next;

	} else {
		$hasBWS = 1;
		# print "\tbwsf: $bwsf\n";
	}

	my $pdff = "$inpath$basename$MAE" . ".pdf" ;
	if ( ! -s $pdff ) {
		print STDERR "pdf $pdff not found - continuing\n" ;
		$haspdf = 0;
	} else {
		$haspdf = 1;
		# print "\tpdff: $pdff\n";
	}

	$hashr = 1;
	my $hrf   = "$inpath$basename$MAE" . '_corrected' . ".bri" ; #debug
	if ( ! -s $hrf ) {
		$hrf   = "$inpath$basename$MAE" . ".bri" ; # omit debug
		if ( ! -s $hrf ) {
			$hrf   = "$inpath$basename$MAE" . ".pbn" ; # omit debug
			if ( ! -s $hrf ) {
				$hrf   = "$inpath$basename$MAE" . ".dup" ; # omit debug
		  if ( ! -s $hrf ) {
				print STDERR "HR $inpath$basename$MAE\.pbn//.dup //.bri not found - continuing\n" ;
				$hashr = 0;
			}
			}
		} 
	} 


	# Now build the ACBLmerge.pl command from the files that exist for 
	# this game.  Not all files will be present.  Minimum req'd are .ACA,
	# .TXT results file (for a team game).

	foreach my $section (keys (%scnhash)) {
		my $sectionresults = $scnhash{$section}{'resf'};
		next if $sectionresults eq '';
		my $pbnf  = "$outpath$basename$MAE.pbn" ; # output pbn

		my $opts = "-tm -as -w -mp -o -dm ";
		my $exe  = "C:\\ACBLmerge\\ACBLmerge2\.4RWG\.pl ";
		my $cmd  = "$exe$opts" ; 
		$cmd .= " -r $sectionresults -fs -mp $prepath$gamef";
		$cmd .= " -iphone -b $bwsf" if $hasBWS;
		$cmd .= " -h $hrf -p $pbnf -dd " if $hashr;
		$cmd .= " -pdf $pdff" if $haspdf;
		$cmd .= " -ih $ihf0name" if $nsections == 1;
		$cmd .= " -ih $scnhash{$section}{'ihfname'}" if $nsections == 2 ; 
		$cmd .= "\ndel $ihf0name" if $nsections == 1 ;
		$cmd .= "\ndel $scnhash{$section}{'ihfname'}" if $nsections == 2 ;

		# place output files in the 'regression' subdir

		print "$cmd \n";
	}

	$lastmonth = substr $gameid,2,2 ; # use this to clear the keys of
																		# %GameId for the next month
}

sub numerically {$a <=> $b};
sub alpha {$a cmp $b};
sub byGameId {
  # probably very costly in cpu effort

	my ($cluba, $clubb, $datea, $dateb, $GameIda, $GameIdb, $MAEa, $MAEb);
	#$_ = $a ;
	#($cluba, $GameIda ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;
	#$_ = $b ;
	#($clubb, $GameIdb ) =
	#/\w:.*\\(\w*results).*(\d{6}\w{2,3})\.json/i ;

	($cluba, $datea, $MAEa ) = $a =~ /(\w*results).*?(\d{6})\.AC(\w)/i ;
	($clubb, $dateb, $MAEb ) = $b =~ /(\w*results).*?(\d{6})\.AC(\w)/i ;
	$GameIda = $datea . $MAEa;
	$GameIdb = $dateb . $MAEb;

	$GameIda cmp $GameIdb
						||
	$cluba cmp $clubb ;
}

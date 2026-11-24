#!/usr/bin/perl -w
#
# Copy a New Deal club html results file to a std ACBL results filename so
# that the club calendar will recognize the filename.  But Instead of a
# straight copy, read/write the TCG results file, replacing the links to the
# PBN and PDF files, which don't work, with links to the PBN files gleaned
# from the TCG results.  Name the new file ex. 230102EA.HTM

my $home  =
"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\";
# "H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\dropbox\\138248\\ResultsHistory";
my @HTMLfiles;

chdir $home or die "Can't cd to $home: $!\n";

foreach my $club ('Corvallis_results','NewDeal_results') {
# foreach my $club ('Corvallis_results') {
	foreach my $year (2020..2023) {
	# foreach my $year (2020) {
		foreach my $mo (1..12) {
	  # foreach my $mo (05) {

		  # debug
			# next unless ($year == 2020 and $mo == 6 ) ;
			# next unless ($year > 2023 ); # limit the sample for debug
			# next if ($club eq 'Corvallis_results' and $year == 2020 and $mo < 5); # started BBO in May 2020
			# next if ($club eq 'Corvallis_results' and $year > 2021 and $mo > 7 ); # stopped BBO in June 2020, except for 5 July game

		  my $month = sprintf "%02u", $mo;
		  my $path = "$club"."\\"."$year"."\\"."$month";
		
		  # print "path = $path \n";
		  my @htmlfiles = glob ("$path\\*.htm*") ; # be sure to get rid of redundant *iphone*.htm files
		  push @HTMLfiles, @htmlfiles;
	  }
	}
}

# print join "\n",@HTMLfiles;

my %GameIds  ;        # define these OUTSIDE the loop so they retain
my $thismonth = ''  ; # their values as you traverse the $htmlf loop
my $lastmonth = '0' ;

foreach my $htmlf (sort @HTMLfiles) {

	# limit the sample for debug
	# next unless ($htmlf =~ /200527\.BB.*?html/) ;

	my ($club, $gameid, $date, $daynite, $MAE, $hour) ;

	# after 12/2022, I save the html files by CTRL-S from the browser; this method does NOT preserve the filename,
	# 230102.BBO2023-01-02_VACB277004_67422_20A.E.html which are stored in their archive;
	# instead it saves the file according to the HTML tag <title>...</title>, which has a different format:
	# Ex: 2023-01-02 #67419 Mid-Valley Open Mon 6 30.html  grump, grump
	if ($htmlf =~ /BBO/) {
	  ($club, $gameid, $date, $MAE) = $htmlf =~ /(\w+_results)\\.*?(\d{6})\.BBO(\d\d\d\d-\d\d-\d\d).*?\.(\w)\.html/;
	} elsif ($htmlf =~ /Mid-Valley/ ) {
	  ($club, $date, $hour) = $htmlf =~ /(\w+_results)\\\d+\\\d+\\([\d-]+) #\d+ Mid-Valley \w+ \w+ (\d+) \d+\.htm/;
		$MAE = $hour == 1 ? 'A' : $hour == 6 ? 'E' : '?';
		($gameid = $date) =~ s/[\s-]//g ; # remove space & '-'
		$gameid =~ s/^20//; #trim '20' from '2023'
		# warn "club $club date $date hour $hour gameid $gameid$MAE\n";
	} else {
		warn "\t\t$htmlf Not a TCG game\n";
		next ;
	}
	
	my @sections ;
	$gameid = $gameid . $MAE ; 

	$thismonth = substr ($gameid,2,2) ; 
	my $thisyear = '20' . substr ($gameid,0,2);

	# give your memory manager a break - clear the keys of %GameIds each month
	%GameIds = () if $thismonth ne $lastmonth;

	if (exists $GameIds{$gameid} ) { # if a duplicate, use Section B..., since BBO does not create sections
	  push(@sections, 'B') ; # a duplicate BBO game, open + 299er maybe
	  $gameid .= $sections[0]; 
  } else {
		$GameIds{$gameid} = ''; # add $gameid to the hash
	  push(@sections, 'A') ; # not a duplicate game (so far)
	  $gameid .= $sections[0]; 
	}
	(my $path) = $htmlf =~ /(\w+_results\\\d+\\\d+\\)/ ;
	my $ACBLresultfn = $path . $gameid . '.HTM' ;

	open (RESULTS, "$htmlf") or die "$htmlf: $!\n";
	open (ACBLRESULTS, ">$ACBLresultfn") or die "$ACBLresultfn : $!\n";

	print STDERR "\n\tCopying file \"$htmlf\" to $gameid\.HTM\n";

	while (<RESULTS>) {
		# chomp;
		if ( />PDF</ ) {
			print ACBLRESULTS 
			"Download hands in <a href=\"$gameid\.pbn\">PBN</a> or <a href=\"$gameid\.pdf\">PDF</a> format ";
			print ACBLRESULTS 
			'(Right click and choose "Save Link As..." in Firefox or "Save Target As..." in IE)<br>',"\n" ;
	  } else {
		  print ACBLRESULTS ;
		}
	}
	close RESULTS; close ACBLRESULTS; 

	$lastmonth = substr $gameid,2,2 ;

}


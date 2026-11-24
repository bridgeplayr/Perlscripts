#!/usr/bin/perl -w
#
# Open the JSON files in \users\rick\documents\bridgedb\*.json and get the fields 
# required to build an eventDB.  JSON files include 3 top level hashes: event, 
# pairs (players), & boards (hands). Unused top level hashes: 'creator', 'version'


	open (EVENTS,  "<events.csv")  or die "events.csv: $!\n";
	open (PAIRS,   "<pairs.csv")   or die "pairs.csv: $!\n";
	open (HANDSDD, "<handsdd.csv") or die "handsdd.csv: $!\n";
	open (RESULTS, "<results.csv") or die "results.csv: $!\n";

	my $tmp;
	my (@EventsFields, @PairsFields, @HandsddFields, @ResultsFields) ;
	#get header rows and stuff each field into an array
	$tmp = <EVENTS>;  chomp $tmp; $tmp =~ s/\t+$//; # strip off trailing tab
	$tmp =~ s/\0//g ; #strip out any nulls
	@EventsFields = split "\t", $tmp ; 

	$tmp = <PAIRS>;   chomp $tmp; $tmp =~ s/\t+$//; # strip off trailing tab
	$tmp =~ s/\0//g ; #strip out any nulls
	@PairsFields = split "\t", $tmp ; 

	$tmp = <HANDSDD>; chomp $tmp; $tmp =~ s/\t+$//; # strip off trailing tab
	$tmp =~ s/\0//g ; #strip out any nulls
	@HandsddFields = split "\t", $tmp ; 

	$tmp = <RESULTS>; chomp $tmp; $tmp =~ s/\t+$//; # strip off trailing tab
	$tmp =~ s/\0//g ; #strip out any nulls
	@ResultsFields = split "\t", $tmp ; 

	# print "events: ",  join "|", @EventsFields,  "\n";
	# print "pairs: ",   join "|", @PairsFields,   "\n";
	# print "handsdd: ", join "|", @HandsddFields, "\n";
	# print "results: ", join "|", @ResultsFields, "\n";

	my (%eField, %pField, %hField, %rField);

	# initialize each array element of @eField{$field} so we don't have to
	# an "if defined" each time we update it
	foreach my $fieldname (@EventsFields) {
		$eField{$fieldname}[0] = 0;
		$eField{$fieldname}[1] = 0;
		$eField{$fieldname}[2] = 0;
		$eField{$fieldname}[3] = 0;
	}
	foreach my $fieldname (@PairsFields) {
		$pField{$fieldname}[0] = 0;
		$pField{$fieldname}[1] = 0;
		$pField{$fieldname}[2] = 0;
		$pField{$fieldname}[3] = 0;
	}
	foreach my $fieldname (@HandsddFields) {
		$hField{$fieldname}[0] = 0;
		$hField{$fieldname}[1] = 0;
		$hField{$fieldname}[2] = 0;
		$hField{$fieldname}[3] = 0;
	}
	foreach my $fieldname (@ResultsFields) {
		$rField{$fieldname}[0] = 0;
		$rField{$fieldname}[1] = 0;
		$rField{$fieldname}[2] = 0;
		$rField{$fieldname}[3] = 0;
	}
	my $linecnt=0;

	while (<EVENTS>) {
		chomp;
		$linecnt++;
		my $line = $_ ;
		$line =~ s/\t+$//; #strip off trailing tab
		$line =~ s/\0+//g; #strip out any null chars
		my @line = split "\t", $line;
		my $fieldindx = 0;
		foreach my $fieldvalue (@line) {
			$fieldvalue =~ s/\s//; # strip off all spaces
			my $length     = split //,$fieldvalue;
			next if not defined $EventsFields[$fieldindx] ; # nasty bug

			$eField{$EventsFields[$fieldindx]}[0] = $length if $length > $eField{$EventsFields[$fieldindx]}[0]; 

 			# how often did fieldvalue have text char(s)
			$eField{$EventsFields[$fieldindx]}[1]++ if $fieldvalue =~ /\D+/;

			# how often did fieldvalue have numbers (or "." or "-") only
			$eField{$EventsFields[$fieldindx]}[2]++ if $fieldvalue =~ /^[\d\.-]+$/; 

			$eField{$EventsFields[$fieldindx]}[3]++ if $length == 0; 
			$fieldindx++;
			}
		# last if $linecnt > 3;
	}

	print "Processed $linecnt lines from events.csv\n\n";
	foreach my $field (@EventsFields) {
		print "$field: ";
		print "maxlength  =$eField{$field}[0]; ";
		print "textual cnt=$eField{$field}[1]; "; 
	 	print "numeric cnt=$eField{$field}[2]; ";
		print "blank cnt  =$eField{$field}[3]\n";
	}

	$linecnt=0;
	while (<PAIRS>) {
		chomp;
		$linecnt++;
		my $line = $_ ;
		$line =~ s/\t+$//; #strip off trailing tab
		$line =~ s/\0+//g; #strip out any null chars
		my @line = split "\t", $line;
		my $fieldindx = 0;
		foreach my $fieldvalue (@line) {
			$fieldvalue =~ s/\s//; # strip off all spaces
			my $length     = split //,$fieldvalue;
			next if not defined $PairsFields[$fieldindx] ; # nasty bug

			$pField{$PairsFields[$fieldindx]}[0] = $length if $length > $pField{$PairsFields[$fieldindx]}[0]; 

 			# how often did fieldvalue have text char(s)
			$pField{$PairsFields[$fieldindx]}[1]++ if $fieldvalue =~ /\D+/;

			# how often did fieldvalue have numbers (or "." or "-") only
			$pField{$PairsFields[$fieldindx]}[2]++ if $fieldvalue =~ /^[\d\.-]+$/; 

			$pField{$PairsFields[$fieldindx]}[3]++ if $length == 0; 
			$fieldindx++;
			}
		# last if $linecnt > 3;
	}

	print "Processed $linecnt lines from pairs.csv\n\n";
	foreach my $field (@PairsFields) {
		print "$field: ";
		print "maxlength  =$pField{$field}[0]; ";
		print "textual cnt=$pField{$field}[1]; "; 
	 	print "numeric cnt=$pField{$field}[2]; ";
		print "blank cnt  =$pField{$field}[3]\n";
	}

	$linecnt=0;
	while (<HANDSDD>) {
		chomp;
		$linecnt++;
		my $line = $_ ;
		$line =~ s/\t+$//; #strip off trailing tab
		$line =~ s/\0+//g; #strip out any null chars
		my @line = split "\t", $line;
		my $fieldindx = 0;
		foreach my $fieldvalue (@line) {
			$fieldvalue =~ s/\s//; # strip off all spaces
			my $length     = split //,$fieldvalue;
			next if not defined $HandsddFields[$fieldindx] ; # nasty bug

			$hField{$HandsddFields[$fieldindx]}[0] = $length if $length > $hField{$HandsddFields[$fieldindx]}[0]; 

 			# how often did fieldvalue have text char(s)
			$hField{$HandsddFields[$fieldindx]}[1]++ if $fieldvalue =~ /\D+/;

			# how often did fieldvalue have numbers (or "." or "-") only
			$hField{$HandsddFields[$fieldindx]}[2]++ if $fieldvalue =~ /^[\d\.-]+$/; 

			$hField{$HandsddFields[$fieldindx]}[3]++ if $length == 0; 
			$fieldindx++;
			}
		# last if $linecnt > 3;
	}

	print "Processed $linecnt lines from handsdd.csv\n\n";
	foreach my $field (@HandsddFields) {
		print "$field: ";
		print "maxlength  =$hField{$field}[0]; ";
		print "textual cnt=$hField{$field}[1]; "; 
	 	print "numeric cnt=$hField{$field}[2]; ";
		print "blank cnt  =$hField{$field}[3]\n";
	}

	$linecnt=0;
	while (<RESULTS>) {
		chomp;
		$linecnt++;
		my $line = $_ ;
		$line =~ s/\t+$//; #strip off trailing tab
		$line =~ s/\0+//g; #strip out any null chars
		my @line = split "\t", $line;
		my $fieldindx = 0;
		foreach my $fieldvalue (@line) {
			$fieldvalue =~ s/\s//; # strip off all spaces
			my $length     = split //,$fieldvalue;
			next if not defined $ResultsFields[$fieldindx] ; # nasty bug

			$rField{$ResultsFields[$fieldindx]}[0] = $length if $length > $rField{$ResultsFields[$fieldindx]}[0]; 

 			# how often did fieldvalue have text char(s)
			$rField{$ResultsFields[$fieldindx]}[1]++ if $fieldvalue =~ /\D+/;

			# how often did fieldvalue have numbers (or "." or "-") only
			$rField{$ResultsFields[$fieldindx]}[2]++ if $fieldvalue =~ /^[\d\.-]+$/; 

			$rField{$ResultsFields[$fieldindx]}[3]++ if $length == 0; 
			$fieldindx++;
			}
		# last if $linecnt > 3;
	}

	print "Processed $linecnt lines from results.csv\n\n";
	foreach my $field (@ResultsFields) {
		print "$field: ";
		print "maxlength  =$rField{$field}[0]; ";
		print "textual cnt=$rField{$field}[1]; "; 
	 	print "numeric cnt=$rField{$field}[2]; ";
		print "blank cnt  =$rField{$field}[3]\n";

	close (EVENTS) ;
	close (PAIRS) ;
	close (HANDSDD) ;
	close (RESULTS) ;
	}

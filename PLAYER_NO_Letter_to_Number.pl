#!/usr/bin/perl -w

# PLAYER_NO_Letter_to_Number.pl PLINFO.csv > PLINFO2.csv
#
# script changes the letter of a player number to its numeric value, then
# outputs the line to STDOUT
#
# use it lak dis: mpletter2number.pl mpnumsandnames.csv>mpnumsandnames2.csv

die <<"MSG2" unless scalar @ARGV > 0;

$0 is expecting an ACBL playerinfo file which contains player numbers in
column labedled PLAYER_NO.  (Column headers are required!)  Change any
PLAYER_NO with its first char letter to its corresponding "number".  This
script converts that letter to its corresponding number I=>0, J=>1 etc

MSG2

	open (MPF, "$ARGV[0]") or die "$ARGV[0]: $!\n";
	my $header = <MPF>;
	chomp $header;

	print $header,"\n"; # don't forget the header line

	my @fields = split /,/, $header;
	my $indx=0;
	foreach my $field (@fields) {
		if ($field =~ /PLAYER_NO/) { # winner
			my $pnumField = $indx;
			# debug
			# print "PLAYER_NO field is $indx\n";
			last;
		}
		$indx++;
	}
	if ($indx > $#fields) {
		print "Failed to find column PLAYER_NO in this file\n" ;
		exit;
	}

	# split each line and modify element $indx, then join the fields back
	# together again, and spit it out - split and spit

	while (<MPF>) {
		chomp;
		# $line = $_ ;
		@fields = split /,/ ;
		next if $fields[$indx] =~ /#/ ; # skip player numbers with #
		if ( $fields[$indx] =~ m/^\D/ ) { # if first char is non-numeric,
			my $num = chr(ord(substr($fields[$indx],0,1))-25) ;
			$fields[$indx] =~ s/^\D/$num/;
		}
		print join ',',@fields,"\n";   # plus you get a bonus comma at the end of the
		                            # line, suitable for importation into an SQL 
																# db with last field = id
	}

	close (MPF) or die "$ARGV[0]: $!\n";


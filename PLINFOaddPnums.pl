#!/usr/bin/perl -w

# convert a PLINFO.csv file from ACBLscore db to match the columns produced by
# DBASE.csv from the ACBLscore.  Not sure why I chose to create a table using
# DBASE, but now I must match it since that is what my queries expect.  Crap.

open (PL, "<H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFO.csv") or die "PLINFO.csv: $!\n";
open (PL2, ">H:\\Documents\\Bridge\\BridgeDB\\csv\\PLINFOaddnums.csv") or die
"PLINFOaddnums.csv: $!\n";

my @pnumname; 
my $newn = 10000;
# print header
print PL2 "LAST_NAME,FIRST_NAME,PLAYER_NO,STREET1,STREET2,CITY,STATE,TOT_POINTS,id\n";
my $foo = <PL>; # gooble header line
while (<PL>) {
	chomp;

	my ($n,$f,$l,$add1,$add2,$city,$st,$country,$mps) = split ',', $_;

	if ($mps eq '') {$mps=0};

	$leadingchar = substr($n,0,1) ; 
	# print "leading char $n $leadingchar\n";
	if ( $leadingchar =~ /[A-Z]/ ) { # if first char of plyrnum is an uc letter,
		# print "$n";
		$num = chr(ord($leadingchar)-25) ; # convert to equiv num
		$n =~ s/^[A-Z]/$num/;
		# print " $leadingchar $num new $n\n";
	}

	if ($n eq '') {
		$n = '#' . $newn++;
	}
	$mps = 0 +$mps; # force conversion from string to numeric
	$reordered = "$l,$f,$n,$add1,$add2,$city,$st,$mps,";
	print PL2 "$reordered\n" ; # add a blank column for 'id'

}


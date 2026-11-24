#!/usr/bin/perl -w
#
# script to build set of ACBLmerge calls to process games which have a
# score file, a bridgemate file, and a hand record file to produce a
# .json data mining file, and PDF hand record as well as the .HTM 
# output files.
#
# Run the script from say, \users\rick\documents\BridgeDB, which is
# where i want the json files to reside.  So I must specify all of the
# other (lengthy) files with full pathnames, since they will reside
# under the $home path (below).
#
# The glob functions are simple since this runs (only) on a windoze
# environment - no need to worry about uc or lc chars in filenames - win
# doesn't care.  They're all the same.  If you just embrace that, you're
# better off.
#
# Put the output HTM files in the pwd too, so that I don't go over my
# limit of file space on the Google drive.  Then, when it's all done,
# ftp all of these new spiffy results files to the website, where they
# will replace the kludgy, old-style Merlin htm files, which had
# problems ...

# my $home  = "C:\\Users\\Rick\\Google Drive\\Documents\\Bridge_Club_business\\albanycorvallisbridgeclub.org\\game_scores\\results"; 
my $CVhome  = "C:\\Users\\Rick\\Google Drive\\Documents\\Bridge_Club_business\\albanycorvallisbridgeclub.org\\game_scores\\Corvallis_results"; 
my $ALBhome = "C:\\Users\\Rick\\Google Drive\\Documents\\Bridge_Club_business\\albanycorvallisbridgeclub.org\\game_scores\\Albany_results"; 
my ($home, $dmprosub) ;

my $cmdfile = "C:\\Users\\Rick\\Documents\\BridgeDB\\callACBLmerge20182.bat" ;
open(DOMERG,">$cmdfile") or die "$cmdfile: $!\n";

foreach my $club ("CV", "ALB") {

	if ( $club eq "CV") {
		$home = $CVhome ;
		$dmprosub = "Corvallis" ;
	}
	elsif ($club eq "ALB" ) {
		$home = $ALBhome ;
		$dmprosub = "Albany" ;
	} else {
		die "Can't find club $club\n";
	}

	chdir $home  or die "Can't cd to $home:  $!\n" ;

	print DOMERG "cd $home\n";

#for my $year (2018)  # no need to loop over just 1 year ...
	my ($foundbws, $foundscrf, $foundhandf, $foundbri) ;
	my ($yy, $mm, $dd, $MAE, $mae) ;

	my $year = "2018" ;
	chdir "$year" or warn "$_: $!";

	# can't use 'for x ( 01 .. 12 )' because 01 comes out 1
	# for my $mo ("01","02","03","04","05","06","07","08","09","10","11","12") {
	my $mo = "01" ;
		next unless -d "$mo" ;
		chdir "$mo" or warn "$_: $!";

		my $yr = substr $year,2,2;
		my $prefix = $yr . $mo ;
		my $pwd = "$year\\$mo" ;
		
		my @resultfiles = glob "${prefix}*.TXT" ;
		my @scorefiles  = glob "${prefix}??.AC[MAE]" ;
		my @BWSfiles    = glob "${prefix}???.BWS" ;
		# my @PBNfiles    = glob "${prefix}*.pbn" ;
		my @BRIfiles    = glob "\\DMPRO\\$dmprosub\\${prefix}*.BRI" ;

		my ($bwsf, $scrf, $handf) ;
		foreach my $f (@resultfiles) {
			# print "Found $f\t";
			(my $date) = $f =~ m/^(\d+)/ ; # yymmdd
			my $Basename = $f ;
			$Basename =~ s/\.TXT// ; # strip off the .TXT fsuffix, leaves
															 # yymmdd[MAE][section][[section]]
			my $htmf = $f ;
			$htmf =~ s/TXT/HTM/ ;

			$yy = substr $date,0,2;
			$mm = substr $date,2,2;
			$dd = substr $date,4,2;
			$MAE = uc substr $f,6,1;
			$mae = lc substr $f,6,1;

			$foundbws = 0;
			foreach (@BWSfiles) {
				if ( m /($date$MAE\.BWS)/ ) {
					$bwsf = $1 ;
					# print "$bwsf\t" ;
					$foundbws++;
					last;
				}
			}

			$foundscrf = 0;
			foreach (@scorefiles) {
				if ( m /($date\.AC$MAE)/ ) {
					$scrf = $1 ;
					# print "$scrf\t" ;
					$foundscrf++;
					last;
				}
			}

			$foundhandf = 0;
			foreach (@BRIfiles) {
				if ( (m /($date$mae\.bri)/i) ) { 
					$handf = $1 ;
					# print "$handf\t" ;
					$foundhandf++;
					last;
				}
			}

			if ( $foundbws and $foundscrf and $foundhandf) {
				print DOMERG 
				"perl \\ACBLmerge\\ACBLmerge.pl -tm -as -dd -iphone -as -w -fs $pwd\\$scrf",
				" -r $f -h \\DMPRO\\$dmprosub\\$handf -mp -b $pwd\\$bwsf -pdf -p -ih \\ACBLmerge\\HTM_Files\\SECTION0.HTM ",
				" -o $htmf -dm \\Users\\Rick\\Documents\\BridgeDB\\$dmprosub\\$Basename.json\n";
			}

			$foundbws = $foundscrf = $foundbri = $foundhandf = 0;
		}
		chdir ".." ;
	#}
	chdir ".." ;
}	



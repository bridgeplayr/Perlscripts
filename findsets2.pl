#!/usr/bin/perl -w
# Run this script from albanycorvallisbridgeclub.org\game_scores\results 
#
# script to build set of ACBLmerge calls to process games which have a
# score file, a bridgemate file, and a hand record file to produce a
# .json data mining file, and PDF hand record as well as the .HTM 
# output files.
#
# Run the callACBLmerge....pl script from \users\rick\documents\BridgeDB, 
# which is
# where I want the json files to reside.  So I must specify all of the
# other (lengthy) files with full pathnames, since they will reside
# under the $home path (below).
#
# The glob functions are simple since this runs (only) on a windoze
# environment - no need to worry about uc or lc chars in filenames -
# win7 doesn't care.  They're all the same.  If you just embrace that, 
# you're better off.
#
# Put the output HTM files in the pwd too, so that I don't go over my
# limit of file space on the Google drive.  Then, when it's all done,
# ftp all of these new spiffy results files to the website, where they
# will replace the kludgy, old-style Merlin htm files, which had
# problems ...

# Header files to be edited and inserted into the header of the
# ACBLmerge HTM recap summary via the -ih option

$sctn0m=
'<title>DDDDDD Game Result</title>
<img src="http://acbridge.org/images/logo2a.jpg">
<br><br><br>
<font size=5>EEEEEE</font size>
<br><br>
<font size=5>DDDDDD Game Result</font size>
<br>
<br>
<br>';

$sctnam=
'<title>DDDDDD Game Result</title>
<img src="http://acbridge.org/images/logo2a.jpg">
<br><br><br>
<font size=5>EEEEEE</font size>
<br><br>
<font size=5>DDDDDD Game Result</font size>
<br>
<bold><h2>SECTION A</bold></h2>
<font size=3><a href="BBBBBB">click here for Section B results</a></font size>
<br>
<br>
<br>';

$sctnbm=
'<title>DDDDDD Game Result</title>
<img src="http://acbridge.org/images/logo2a.jpg">
<br><br><br>
<font size=5>EEEEEE</font size>
<br><br>
<font size=5>DDDDDD Game Result</font size>
<br>
<bold><h2>SECTION B</bold></h2>
<font size=3><a href="AAAAAA">click here for Section A results</a></font size>
<br>
<br>
<br>';

my $home  =   "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\results"; 
my $CVhome  = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\Corvallis_results"; 
my $ALBhome = "C:\\Users\\Rick\\Documents\\albanycorvallisbridgeclub.org\\game_scores\\Albany_results"; 
my $dmprosub = "C:\\DMPRO";
my %month = 
	(
		'01' => 'January',
		'02' => 'February',
		'03' => 'March',
		'04' => 'April',
		'05' => 'May',
		'06' => 'June',
		'07' => 'July',
		'08' => 'August',
		'09' => 'September',
		'10' => 'October',
		'11' => 'November',
		'12' => 'December', 
	);

my $batfile = "C:\\Users\\Rick\\Documents\\BridgeDB\\callACBLmerge_2010_2017.bat" ;
open (DOMERG,">$batfile") or die "$batfile: $!\n";

#foreach my $club ("CV", "ALB") 

#	if ( $club eq "CV") {
#		$home = $CVhome ;
#		$dmprosub = "C:\\DMPRO\\Corvallis" ;
#	}
#	elsif ($club eq "ALB" ) {
#		$home = $ALBhome ;
#		$dmprosub = "C:\\DMPRO\\Albany" ;
#	} else {
#		die "Can't find club $club\n";
#	}

	chdir $home  or die "Can't cd to $home:  $!\n" ;

	print DOMERG "cd $home\n";

	my ($foundbws, $foundscrf, $foundhandf, $foundbri, $foundpdf) ;
	my ($yy, $mm, $dd, $MAE, $mae) ;

	#my $pwd = `cd`;
	#print "pwd=$pwd\n";
for my $year (2010 .. 2017)  {
	#my $year = "2018" ;
	chdir "$year" or warn "chdir $year failed $_: $!\n";

	# can't use "for x ( 01 .. 12 )" because 01 comes out 1
	for my $mo ("01","02","03","04","05","06","07","08","09","10","11","12") {
	# my $mo = "01" ;
		next unless -d "$mo" ;
		chdir "$mo" or warn "$_: $!";

		my $yr = substr $year,2,2; # strip 20 from 2018
		my $prefix = $yr . $mo ;
		my $subdir = "$year\\$mo" ;
		
		# N.B. glob returns filenames NOT pathnames
		my @resultfiles = glob "${prefix}*.TXT" ;
		my @scorefiles  = glob "${prefix}??.AC[MAE]" ;
		my @BWSfiles    = glob "${prefix}???.BWS" ;
		my @PBNfiles    = glob "${prefix}*.pbn" ;
		my @BRIfiles    = glob "${prefix}*.BRI" ;
		my @PDFfiles    = glob "${prefix}*.pdf" ; # problem - some are .pdf, some are .PDF

		$resultfilelist = join ",", @resultfiles; # make a list to search later
		# print join " ",@resultfiles, "\n";
		my ($bwsf, $scrf, $handf, $pdff) ;
		foreach my $f (@resultfiles) {
			# print "Found $f\t";
			(my $yymmdd)   = $f =~ /^(\d+)/ ;
			(my $section)  = $f =~ /\d+\w(\w+)\.TXT/ ;
			(my $Basename) = $f =~ /(\d+\w+)\.TXT/ ; # strip off the .TXT suffix, 
				     # leaving yymmdd(MAE)(section)[(section)]

			my $day = substr $yymmdd,4,2;
			$day =~ s/^0// ; # strip leading zero

			my $datestr = "$month{$mo} $day, $year";

			# extract the event name from the results file
			my $event ;
			open (RESULTS, "$f") or die "$f: $!\n";
			while (<RESULTS>) {
				if ( m/EVENT>(.*?)\|/ ) { # minimal match since several "|"
					($event) = $1 ;
					last ;
				}
			}
			close (RESULTS) or die "$f: $!\n";

			if (not defined $event) {
				print "no event name found in results file $f\n" if not defined $event;
				next ; # next file in @resultfiles
			}
			$event   =~ s/\s*$//; #strip off trailing spaces

			my $sctnaHTM  = $Basename . ".HTM"; # the recap summary
			my $sctnbHTM  = $sctnaHTM ;
			   $sctnbHTM  =~ s/A\./B./;

			my $sctnahtml = $Basename . ".html"; # the -ih insert file
			my $sctnbhtml = $sctnahtml ;
			   $sctnbhtml =~ s/A\./B./;

		 	$sectionBresults = $f;
			$sectionBresults =~ s/A\./B./ ; # B sctn results file to look for
			$sectionBresults =~ s/A\./B./ ; # B sctn results file to look for
			# print "$Basename $sectionBresults\n";
			# print "found $sectionBresults\n" if  $resultfilelist =~ m/$sectionBresults/ ;

			# if this is an A section result, and if find a B section result,
			# edit strings sctnahdr & sctnbhdr, & write YYMMDD(MAE)(A + B).html 
			# files in pwd.  Run ACBLmerge for A, then B.
			# Otherwise, edit sctn0hdr string, and write YYMMDD(MAE)A.html .  Run
			# ACBLmerge for sectionA results only.
			if ($section eq 'A' and $resultfilelist =~ m/$sectionBresults/ ) {

					my $sctnahdr = $sctnam ;
					   $sctnahdr =~ s/DDDDDD/$datestr/gm ;
					   $sctnahdr =~ s/EEEEEE/$event/gm ;
					   $sctnahdr =~ s/BBBBBB/$sctnbHTM/gm ;

					my $sctnbhdr = $sctnbm ;
					   $sctnbhdr =~ s/DDDDDD/$datestr/gm ;
					   $sctnbhdr =~ s/EEEEEE/$event/gm ;
					   $sctnbhdr =~ s/AAAAAA/$sctnaHTM/gm ;

					open  (SCNTAhtml, ">$sctnahtml") or 
						           die "$sctnahtml: $!\n";
					print SCNTAhtml $sctnahdr;
					close (SCNTAhtml) or 
						           die "$sctnahtml: $!\n";

					open  (SCNTBhtml, ">$sctnbhtml") or 
						           die "$sctnbhtml: $!\n";
					print SCNTBhtml $sctnbhdr;
					close (SCNTBhtml) or 
									     die "$sctnbhtml: $!\n";

			} elsif ($section =~ /[A-Z]/) { # if just one section
					my $sctn0hdr = $sctn0m; 
					   $sctn0hdr =~ s/DDDDDD/$datestr/gm ;
					   $sctn0hdr =~ s/EEEEEE/$event/gm ;

					open  (SCNT0html, ">$sctnahtml") or 
                       die "$sctnahtml: $!\n";
					print SCNT0html $sctn0hdr;
					close (SCNT0html) or 
					             die "$sctnahtml: $!\n";
			}
			# next ; # skip next steps ...

			# ?? if m/${Basename}AA/ ;
			$yy = substr $yymmdd,0,2;
			$mm = substr $yymmdd,2,2;
			$dd = substr $yymmdd,4,2;
			$MAE = uc (substr $f,6,1);
			$mae = lc (substr $f,6,1);

			$foundbws = 0;
			foreach (@BWSfiles) {
				if ( m /($yymmdd$MAE\.BWS)/ ) {
					$bwsf = $1 ;
					# print "$bwsf\t" ;
					$foundbws++;
					last;
				}
			}

			$foundscrf = 0;
			foreach (@scorefiles) {
				if ( m /($yymmdd\.AC$MAE)/ ) {
					$scrf = $1 ;
					# print "$scrf\t" ;
					$foundscrf++;
					last;
				}
			}

			$foundhandf = 0;
			foreach (@BRIfiles, @PBNfiles) {
				if ( (m /($yymmdd$mae\.bri)/i or
				      m /($yymmdd$mae\.pbn)/i) ) { 
					$handf = $1 ;
					# print "$handf\t" ;
					$foundhandf++;
					last;
				}
			}

			$foundpdf = 0;
			foreach (@PDFfiles) {
				if ( m /($yymmdd$mae\.pdf)/i ) { 
					$pdff = $1 ;
					# print "$pdff\t" ;
					$foundpdf++;
					last;
				}
			}
			# form the -pdf option, or not
			my $pdfopt;
			if ($foundpdf ) {
				$pdfopt = "-pdf $pdff" ;
			} else {
				print "no pdf file found for $yymmdd$mae\n";
				$pdfopt = "" ;
			}

			my $HTMf = $f ;
			$HTMf   =~ s/TXT/HTM/ ;
			my $ihfile = $f ;
			$ihfile =~ s/TXT/html/ ;

			if ( $foundbws and $foundscrf and $foundhandf) {
				print DOMERG 
				"perl \\ACBLmerge\\ACBLmerge.pl -tm -as -dd -iphone -as -w -fs $subdir\\$scrf",
				" -r $subdir\\$f -h $subdir\\$handf -mp -b $subdir\\$bwsf $pdfopt -p ",
				" -ih $subdir\\$ihfile ",
				" -o $subdir\\$HTMf -dm \\Users\\Rick\\Documents\\BridgeDB\\$Basename.json\n";
				# presumes the bat file runs from $home, which you cleverly achieved 
				# by inserting "cd $home" into the DOMERG file handle.
			}

			$foundbws = $foundscrf = $foundbri = $foundhandf = $foundpdf = 0;
		}
		chdir ".." ;
	} # next mo
	chdir ".." ;
} # next year


#!/usr/bin/perl -w

# $results_file = $ARGV[0];
#
# script builds the html header file required by the ACBLmerge.pl
# script to be inserted to show the logo, the event, and, if two
# sections, show a link to the other section.
#
# Provide the .TXT score file(s), and it will output the html file in 
# that same directory.
#
# use it lak dis: makehtmlHeader.pl 180213AA.TXT 180213AB.TXT for a two
# section game.  If just one section, enter the single results file.

die <<"MSG2" unless scalar @ARGV > 0;

$0 is expecting one or more .TXT results files from which it builds the
html header files to insert into the .HTM results in the ACBLmerge.pl
command option '-ih YYMMDDAA.html'

MSG2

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

		if (scalar @ARGV == 1 ) { # only 1 filename e.g. yymmddAA.TXT; occasionally yymmddAAB.TXT

			my $f = $ARGV[0] ;
			my $path ;
			# print "Found $f\n";
			if ( $f =~ /(.*\\)/ ) { # this match is windoze specific
				$path  = $1 ;								# since path is separated by \ instead of linux /
			} else { $path = "" ;}
																				
			(my $filename) = $f =~ /.*\\+(.*)$/ if $path ne "";
			($filename) = $f =~ /(.*)$/ if $path eq "";

			(my $yymmdd)   = $filename =~ /^(\d+)/ ;
			(my $section)  = $filename =~ /\d+\w(\w+)\.TXT/i ;
			(my $Basename) = $filename =~ /(\d+\w+)\.TXT/i ; # strip off the .TXT suffix, 
																											 # leaving yymmdd(MAE)(section)[(section)]
			# print "arg=$f\tpath:$path\tfilename:$filename\tyymmdd:$yymmdd\tsection:$section\tBasename:$Basename\n";

			my $day   = substr $yymmdd,4,2;
			my $mo    = substr $yymmdd,2,2;
			my $year  = '20' . substr $yymmdd,0,2;
			$day =~ s/^0// ; # strip leading zero

			my $datestr = "$month{$mo} $day, $year";
			#print "datestr:$datestr\n";

			# extract the event name from the results file
			my $event ;
			open (RESULTS, "$ARGV[0]") or die "$ARGV[0]: $!\n";
			while (<RESULTS>) {
				if ( m/EVENT>(.*?)\|/ ) { # minimal match since several "|"
					($event) = $1 ;
					last ;
				}
			}
			close (RESULTS) or die "$ARGV[0]: $!\n";

			if (not defined $event) {
				print "no event name found in results file $ARGV[0]\n" if not defined $event;
				$event = "No Event Name" ;
				#next ; # next file in @resultfiles
			}
			$event   =~ s/^\s*//; #strip off leading spaces
			$event   =~ s/\s*$//; #strip off trailing spaces

			my $sctn0hdr = $sctn0m; 
				 $sctn0hdr =~ s/DDDDDD/$datestr/gm ;
				 $sctn0hdr =~ s/EEEEEE/$event/gm ;

			my $sctnahtml = $path . $Basename . ".html"; # the -ih insert file
			open  (SCNT0html, ">$sctnahtml") or die "$sctnahtml: $!\n";
			print SCNT0html $sctn0hdr;
			close (SCNT0html) or die "$sctnahtml: $!\n";
			print "Created html header file $sctnahtml\n\n";
		} 
		else {

#		 2 files provided.  E.g. yymmddAA.TXT & yymmddAB.TXT or ..EA.TXT & ..EB.TXT etc.
			my $f = $ARGV[0] ;
			#print "Found $f\n";
			(my $path)     = $f =~ /(.*\\)/ ; # this match is windoze specific
																				# since path is separated by \ instead of linux /
			(my $filename) = $f =~ /.*\\(.*)$/ ; # everything after last "\" in path 
			(my $yymmdd)   = $filename =~ /^(\d+)/ ;
			(my $section)  = $filename =~ /\d+\w(\w+)\.TXT/i ;
			(my $Basename) = $filename =~ /(\d+\w+)\.TXT/i ; # strip off the .TXT suffix, 
				     # leaving yymmdd(MAE)(section)[(section)]
			#print "path:$path\tfilename:$filename\tyymmdd:$yymmdd\tsection:$section\tBasename:$Basename\n";

			my $day   = substr $yymmdd,4,2;
			my $mo    = substr $yymmdd,2,2;
			my $year  = '20' . substr $yymmdd,0,2;
			$day =~ s/^0// ; # strip leading zero

			my $datestr = "$month{$mo} $day, $year";
			#print "datestr:$datestr\n";

			# extract the event name from the results file
			my $event ;
			open (RESULTS, "$ARGV[0]") or die "$ARGV[0]: $!\n";
			while (<RESULTS>) {
				if ( m/EVENT>(.*?)\|/ ) { # minimal match since several "|"
					($event) = $1 ;
					last ;
				}
			}
			close (RESULTS) or die "$ARGV[0]: $!\n";

			if (not defined $event) {
				print "no event name found in results file $ARGV[0]\n" if not defined $event;
				$event = "No Event Name" ;
				#next ; # next file in @resultfiles
			}
			$event   =~ s/^\s*//; #strip off leading spaces
			$event   =~ s/\s*$//; #strip off trailing spaces

			my $sctnaHTM  = $Basename . ".HTM"; # the recap summary - NO PATH!
			my $sctnbHTM  = $sctnaHTM ;
			   $sctnbHTM  =~ s/A\./B./;

			my $sctnahtml = $path . $Basename . ".html"; # the -ih insert file
			my $sctnbhtml = $sctnahtml ;
			   $sctnbhtml =~ s/A\./B./;

			my $sctnahdr = $sctnam ;
				 $sctnahdr =~ s/DDDDDD/$datestr/gm ;
				 $sctnahdr =~ s/EEEEEE/$event/gm ;
				 $sctnahdr =~ s/BBBBBB/$sctnbHTM/gm ;

			my $sctnbhdr = $sctnbm ;
				 $sctnbhdr =~ s/DDDDDD/$datestr/gm ;
				 $sctnbhdr =~ s/EEEEEE/$event/gm ;
				 $sctnbhdr =~ s/AAAAAA/$sctnaHTM/gm ;

			open  (SCNTAhtml, ">$sctnahtml") or die "$sctnahtml: $!\n";
			print SCNTAhtml $sctnahdr;
			close (SCNTAhtml) or die "$sctnahtml: $!\n";

			open  (SCNTBhtml, ">$sctnbhtml") or die "$sctnbhtml: $!\n";
			print SCNTBhtml $sctnbhdr;
			close (SCNTBhtml) or die "$sctnbhtml: $!\n";

			print "Created html header files $sctnahtml & $sctnbhtml\n\n";
		}

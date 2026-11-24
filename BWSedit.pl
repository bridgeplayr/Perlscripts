#!/usr/bin/perl -w
#
# Rick Garvin
# 
# This software adds missing results to the ReceivedData table from a BWS Bridgemate 
# file.  
########################################################################################
#
# YOU MUST COPY THE ORIGINAL BWS FILE TO A NEW FILE, LIKE 250910A.BWS -> 250910A_ORIG.BWS
# BEFORE RUNNING THIS PROGRAM BECAUSE THIS PROGRAM OVERWRITES YOUR INPUT BWS FILE!!!!
#
########################################################################################
# The new values are in a csv (or tab-separated-values) file.  The added-results file is
# expected to list the missing data in this order:
# 
#  Section Table Round Board NSPair EWPair cntrct NSEW result dclr Lead
#
# 	Only a few fields may be null: cntrct, result, Lead, all of which may be null
# when the board status for this round is 'Not played' as indicated in the Remarks field.
#
#
# Use it lak dis:
# 	perl BWSDBedit1.pl -d -f 250910A.csv 250910A.BWS
#
#
# Taken from the Bridgemate Developer's Guide
# This is the description of the "ReceivedData" table

# "ReceivedData" table
# This table contains the score data which is received by the Wireless Bridgemate Server. Each
# recorded score is stored in a new record.

# ID
# Autonumbering field which adds an ID for each score.

# Section
# Contains the numeric ID of the section to which the score belongs. This field refers to the ID field in the Section
# table

# Table
# Contains the number of the table where the score was registered.

# Round
# Containts the number of round in which the score was registered.

# Board
# Contains the number of the board at which the score was registered.

# PairNS
# Contains the number of the north-south pair as it was uploaded to the server according to the
# movement.

# PairEW
# Contains the number of the east-west pair as it was uploaded to the server according to the
# movement.

# Declarer
# Contains the number of the pair that was the declarer on this board.

# NS/EW
# Contains the declarer's direction: N, S, E, or W.

# Contract
# Contains the contract of the result. Notations:
# 	t c x (t = 1-7 ; c = C/D/H/S/NT ; x = x/xx; PASS) 
# 	Examples :
# 	1 H
# 	2 NT
# 	4 S x
# 	3 D xx
# 	7 C
# 	PASS

# 	Contract field is blank in the following situations :
# 	- arbitral score given by the tournament director
# 	- board not played

# Result
# Contains the result. Possible notations are:
# 	-1
# 	-2
# 	...
# 	-13
# 	= (contract exactly made)
# 	+1
# 	+2
# 	...
# 	+6
# 	Result field is null in the following situations :
# 	- arbitral score given by the tournament director
# 	- board not played
# 	- PASS

# LeadCard - null if passout, not played, arbitral score
# Text field containing the lead card.
# Examples:
# 	S2 (2 of spades)
# 	DA (Ace of diamonds)
# 	C10 (10 of clubs)

# Remarks
# This field contains special information about:
# 	- Board played in wrong direction: "Wrong direction"
# 	- Arbitral score: "Arbitral score" when undecided, or the arbitral score itself.
# - Board not played: "Not played"
# See the chapter Retrieving results for more information.

# DateLog
# Contains the date when the score was registered/updated in the database.

# TimeLog
# Contains the time when the score was registered/updated in the database.

# Processed
# Yes/no field which can be used by external programs to indicate whether the record has been
# processed.

# ExternalUpdate
# Yes/no field which can be used by external programs to indicate whether the record has been updated
# by the external program.

# Processed1 ... Processed4
# Same field as "Processed" which can be by used by other external programs.

# Erased
# Yes/no field which determines if the score has been deleted from the server by a remote Bridgemate.
# Yes value means deleted.

# SuspiciousContract
# Contains a value indicating whether a contract has been flagged as suspicious by BCS.
# 0 = not a suspicious contract
# 1 = suspicious contract
# 2 = suspicious contract, but confirmed as correct by TD


use Getopt::Std;
use DBI;
use strict;

# use Config;
# use URI::Escape;
my $VERSTR = '1.0' ; # 6-Feb-2023
   $VERSTR = '2.0' ; #15-Sep-2025

my $EXIT_SUCCESS              =   0;
my $EXIT_NEED_PERL_PACKAGE    =  -9;

our ($opt_d, $opt_f); # req'd when 'strict'
getopts("df:"); 
# getopts("df:"); # if '-d' = flag; $opt_d = 0/1
#                      '-f' = arg;  $opt_f = csv filename: 

print "debug mode on\n" if $opt_d ;

(my $bname = $0) =~ s/.*[\\\/]//;

if ( scalar(@ARGV) == 0 ) {
  
  warn "\n  Missing parameter(s)\n";
  
  warn << "DONE";

  Usage: -d -f csvfile BWS_file $bname 

  BE SURE YOU HAVE SAVED YOUR ORIGINAL BWS BEFORE RUNNING THIS PROGRAM
	BECAUSE THIS PROGRAM OVERWRITES YOUR INPUT BWS FILE!!!!!

  Reads the BWS file, then adds missing results from a CSV or
  a tab-separated-values file.

	-f file [csv or tab-separated results (header optional) with records to be appended to BWS file]

	Required order of fields in csv file:
	   Section Table Round Board NSPair EWPair cntrct NSEW result dclr Lead
	     1       5     8     7     2      4     3 S     S   -1     2    C4

	Most fields must be non-null. (exc cntrct, NSEW, result, Lead)

	-d debug msgs

DONE

  exit($EXIT_SUCCESS);
}

my ($BWSfile, $inputdsn, $inputdbh, $sth, $sql);

$BWSfile = $ARGV[0];

# open the file of results-to-be-added: "-f <file>"
if ($opt_f) {
  open (CSV, "<$opt_f") or die "$opt_f : $!\n";
} else {
	die "You must specify a csv or a tab-separated results file to be appended to the BWS file \n$BWSfile \nvia option -f <file> - header optional.";
}

print STDERR "\n";
print STDERR "\n";
print STDERR "\n\t###################################################\n";
print STDERR "\n\t#                                                 #\n";
print STDERR "\n\t# Save your BWS file before running this program. #\n";
print STDERR "\n\t# This program overwrites your BWS file.          #\n";
print STDERR "\n\t#                                                 #\n";
print STDERR "\n\t#    Are you ready? y/n                           #\n";
print STDERR "\n\t#                                                 #\n";
print STDERR "\n\t###################################################\n\n\n";

###  Perl sucks at keyboard input
use Term::ReadKey;
my $key;
ReadMode 'cbreak';

$key = ReadKey(0);
while ( $key ne 'y' ) {
	print STDERR "\n\t#    Are you ready NOW? (y/n)                     #\n";
	$key =	ReadKey(0);
}

ReadMode 'normal';

###  Perl sucks at keyboard input


requirePackage('DBI', 'Reading Bridgemate / BridgePad / BridgeScorer file');
requirePackage('DBD::ODBC', 'Reading Bridgemate / BridgePad / BridgeScorer file');
    
$inputdsn = "driver=Microsoft Access Driver (*.mdb);dbq=$BWSfile";

$inputdbh = DBI->connect("dbi:ODBC:$inputdsn", {ReadOnly => 0, PrintError => 1});
    
if (!$inputdbh) { warn "Database open for $BWSfile failed. Was it a BWS file?\n" . DBI->errstr; }
    
print STDERR "\n\tProcessing input file $BWSfile\n\n";

# Get a row to extract TimeLog and DateLog strings
$sql = "SELECT DateLog, TimeLog FROM ReceivedData WHERE ID=1";
my @first_row = $inputdbh->selectrow_array($sql) ;
warn "Database query failed: $sql\n" . $inputdbh->errstr if $inputdbh->err;  

# print "Datelog, TimeLog: ", join ",", @first_row,"\n\n" if $opt_d ;
my $DateLog = $first_row[0];
my $TimeLog = $first_row[1];

($DateLog,undef) = split /\s/, $DateLog ; # save date, discard time
(undef, $TimeLog) = split /\s/, $TimeLog ; # discard date, save time
print "\tDateLog=$DateLog TimeLog=$TimeLog\n\n\n" if $opt_d ;


#################################################################################
#############################   ReceivedData table     ##########################
#################################################################################

# insert missing results into the BWS - N.B. the entries are not db column order!
# Insert 14 fields, but only 11 are expected to be found in the csv or
# tab-separated input file.  Append these constant fields: 
# 	'Remarks', 'DateLog' & 'Timelog'

# It would be good practice to read the fields from the header of the csv
# file, then build the "INSERT INTO" SQL using those fields, since if the order
# doesn't match what you've built below, you may put the csv data in the wrong
# column.

	$sth = $inputdbh->prepare( q{
		INSERT INTO ReceivedData 
		( Section, `Table`, Round, Board, PairNS, PairEW, Declarer,  
		  `NS/EW`, Contract, Result, LeadCard, Remarks, DateLog, TimeLog )
			VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
	}) or die $inputdbh->errstr;

	my $remark = 'Added postgame';
	# keyboard correction method:
	#
	#while (<STDIN>) { # keyboard entry.  ugh.
	# chomp;
	#	my $line = uc($_) ;
	#	last if $line eq '';
	#	print "$line\n" ;
	# print "Look ok?(y/n)\n";
	# $ans = <STDIN> ; chomp $ans;
	# next if $ans =~ /n/i ;
	#}

	my ($i, $linenum, $commacount, $tabcount, $separator, $line);
	$linenum = $i = 0 ;

	# read the csv file of results-to-be-added
	while (<CSV>) {
	  chomp;
		# $line = uc($_) ;
		$line = $_ ;
		next if /pair/i; # discard header

		if ($i == 0) { # do only on first non-header row
		  $commacount = $line =~ s/,/,/g; # csv?
		  $tabcount   = $line =~ s/\t/\t/g; # tab-separated?
      $separator = $commacount > 0 ? ','  : 
									 $tabcount   > 0 ? '\t' : '?';
			$i++ ;
			# print "commacount=$commacount; tabcount=$tabcount; separator=$separator\n\n";
		}
		die "data in the file-of-results-to-be-added must separated by comma or tab.  Found neither." if $separator eq '?' ;

		my @args = split /$separator/, $line; # not in db column order!

		# Pad missing fields
		$#args = 11;  # Ensures array has 12 elements
		
		# Normalize: trim whitespace and convert empty strings to undef
		for my $i (0..11) {
			$args[$i] = undef if !defined($args[$i]) || $args[$i] =~ /^\s*$/;
		}

		# handle 'Not played' bds
		if (defined $args[11] and $args[11] =~ /not played/i) {
		 	$args[7] = 'N' ;      # default for NS/EW if 'not played'
			$args[9] = $args[4] ; # default for $args[9] (declr) = $args[4] (PairNS) if 'not played'
		 	$args[6] = ' ' ;      # default for cntrct if 'not played'
		 	$args[8] = ' ' ;      # default for result if 'not played'
		 	$args[10] = ' ' ;     # default for Lead if 'not played'
		} else {
			$args[11]	= $remark;
		}

		validate_data($line, @args ) ;

		if ($linenum % 40 == 0) { # print header every 40 lines
			print "\tSection\tTable\tRound\tBoard\tPairNS\tPairEW\tCntrct\tNS/EW\tResult\tDeclr\tLead\tRemarks\t\t\tDatelog\t\tTimelog\n";
		}
		print "\t", join "\t",@args,"\t$DateLog\t$TimeLog\n";
		$linenum++ ;

		#   0      1      2    3    4      5      6      7    8      9    10	  11
	  #Section Table Round Board NSPair EWPair cntrct NSEW result dclr# Lead Remarks
		#  Add Remarks, DateLog & TimeLog

		$sth->execute ( 
			$args[0], $args[1], $args[2], $args[3], $args[4], $args[5], $args[9], 
		 	$args[7], $args[6], $args[8], $args[10], $args[11], $DateLog, $TimeLog
		  ) or die $inputdbh->errstr;
		if ($opt_d) {
			# ReNormalize: insert '-' if ! defined 
			for my $i (0..10) {
				$args[$i] = '-' if !defined($args[$i]) ;
			}

#		  print "\t\tadding result to the 'ReceivedData' table\n",
#		"\tSection\tTable\tRound\tBoard\tPairNS\tPairEW\tCntrct\tNS/EW\tResult\tDeclr\tLead\tRemarks\t\tDateLog\tTimeLog\n\t",
#join "\t",@args,"\t$DateLog\t$TimeLog\n\n";
#join "\t",@args,"$remark\t$DateLog\t$TimeLog\n\n";
		}

  }

	close $BWSfile;
	close CSV ;

  $inputdbh->disconnect;

#################################################################################
#################################################################################
sub validate_data {
	my $line = shift @_ ; 
	my @arg = @_ ;

	# checks: 
	# 	arg[0] (section) /\d+/
	# 	arg[1] (table) /\d+/
	# 	arg[2] (round) /\d+/
	# 	arg[3] (bd) /\d+/
	# 	arg[4] (NSpair) /\d+/
	# 	arg[5] (EWpair) /\d+/
	# 	arg[6] (contract) /\d\s[C|D|H|S|NT]\s*[x]*/ e.g. 7NT 
	# 	arg[7] (NS/EW) in set [NSEW]
	# 	arg[8] (result) in set [=+-\d+]
	# 	arg[9] (declarer) == arg[4] or arg[5] 
	# 	arg[10] (Lead) == /\w\d/ or /\w\w/  e.g. H8 or SA

	if (($arg[0] !~ /\d+/) or 
		  ($arg[1] !~ /\d+/) or
		  ($arg[2] !~ /\d+/) or
		  ($arg[3] !~ /\d+/) or
		  ($arg[4] !~ /\d+/) or
		  ($arg[5] !~ /\d+/) ) {
		print "input=\t$line\n\tSection, Table, Round, Board, NSpair#, EWpair# all expected to be numeric.  Instead, found \n";
		print "\t$arg[0]";
		print "\t$arg[1]";
		print "\t$arg[2]";
		print "\t$arg[3]";
		print "\t$arg[4]";
		print "\t$arg[5]\n\tExiting\n";
		die "non-numeric value; stopped "; 
	}
	# validate non-PASSOUT (played) board results
	if ($arg[6] !~ /PASS/i and $arg[11] !~ /Not played/i) {
		if ($arg[6] !~ /^[1-7]\s(?:C|D|H|S|NT)(?:\s(?:x|xx))?$/ ) {
			print "input=\t$line\n\tContract expected to be like 3 NT xx.  Instead, found field[6]=$arg[6]\n\tExiting\n";
			die "stopped ";
		}
		if ($arg[7] !~ /[NSEW]/) {
			print "input=\t$line\n\tDeclarer seat expected to be [NSEW].  Instead, found field[7]=$arg[7]\n\tExiting\n";
			die "stopped ";
		}

		if ($arg[8] !~ /[\d=\+-]+/) {
			print "input=\t$line\n\tNon-PASSOUT result expected to be +-numeric or =.  Instead, found field[8]=$arg[8]\n\tExiting\n";
			die "stopped ";
		}

		if ($arg[9] != $arg[4] and $arg[9] != $arg[5]) {
			print "input=\t$line\n\tDeclaring pair# must be either $arg[4] or $arg[5].  Instead, found field[9]=$arg[9]\n\tExiting\n";
			die "stopped "; 
		} 
		if ($arg[9] == $arg[4] and $arg[7] !~ /[NS]/ ) {
			print "input=\t$line\n\tSince NSpair# $arg[4] is declaring, field[7] must be either N or S.  Instead, found field[7]=$arg[7]\n\tExiting\n";
			die "stopped ";
		}
		if ($arg[9] == $arg[5] and $arg[7] !~ /[EW]/ ) {
			print "input=\t$line\n\tSince EWpair# $arg[5] is declaring, field[7] must be either E or W.  Instead, found field[7]=$arg[7]\n\tExiting\n";
			die "stopped "; 
		}
		if (defined $arg[10] and $arg[10] !~ /^[CDHS][0-9AKQJ]{1,2}$/ ) { # account for darn 10
			print "input=\t$line\n\tLead not formatted like S10 or CK.  Instead, found field[10]=$arg[10]\n\tExiting\n";
			die "stopped "; 
		}
	}
	return;
}

sub requirePackage {
  # FUNCTIONALTY - Optional description of software functionality requiring the package.
  my ($packageName, $functionality) = @_;

  eval "require $packageName";
  if ($@) {
    if ($^O ne 'MSWin32') {
      print STDERR <<"DONE";
$functionality
requires the $packageName Perl package.
Please install it. Automatic package installation is only provided for the
ActiveState distribution on Windows. If you have CPAN installed, the following
command might work:

  cpan -i $packageName  

DONE
      exit($EXIT_NEED_PERL_PACKAGE);
    }
    
    my $cmd = "ppm install $packageName";

      print STDERR <<"DONE";
$functionality
requires the $packageName Perl package.
Trying to install this package (and any dependencies) automatically
using the ActivePerl Perl Package Manager (PPM) ...

  Executing: $cmd

Package installation could take a couple of minutes.

DONE

    my $result = system($cmd);
    
    eval "require $packageName";
    if ($@) {
      print STDERR <<"DONE";
Attempt to install $packageName Perl package failed. Possible reasons
include: (1) Unable to install to Perl package area (you may need
Administrator permissions), (2) PPM is not on the System search path,
(3) Using Strawberry Perl instead of ActiveState Perl, or (4) there is
no network connection. The error code returned from executing
\"$cmd\" was: $result.

Try installing the $packageName Perl package manually.
   
DONE
      exit($EXIT_NEED_PERL_PACKAGE);
    }
  }
}

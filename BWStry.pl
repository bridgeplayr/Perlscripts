#!/usr/bin/perl
#
# Rick Garvin
# 
# This software reads the ReceivedData table and the Section table from a BWS Bridgemate 
# file, and presents the content in a CSV file.
#

use DBI;
use Getopt::Std;

my $VERSTR = '1.0' ; # 6-Feb-2023

my $EXIT_SUCCESS              =   0;
my $EXIT_NEED_PERL_PACKAGE    =  -9;


my $home  =
"H:\\Documents\\bridge\\albanycorvallisbridgeclub\.org\\game_scores\\";

chdir $home or die "Can't cd to $home: $!\n";
(my $bname = $0) =~ s/.*[\\\/]//;

if ( scalar(@ARGV) == 0 ) {
  
  warn "\n  Missing parameter(s)\n";
  
  warn << "DONE";

  Usage: $bname BWS file(s)

  Reads each BWS file, creating a CSV equivalent file.

	-d debug msgs

DONE

  exit($EXIT_SUCCESS);
}

getopts("d"); 
# getopts("pf:"); # if '-p' arg is entered, $opt_p is true, else false, and
#                      '-f' expects a following argument, so $opt_f = value following '-f'

my ($bws, $brn, $bsc, $dsn, $dbh, $sth, $tblinfo);
my $ctrcnt = 0; my $leadcnt = 0;
my $bwsHasConts = 0; my $bwsHasLeads = 0;


foreach my $BWSfile (@ARGV) {

	print STDERR "\n\tProcessing input file $BWSfile\n\n";

#  requirePackage('DBI', 'Reading Bridgemate / BridgePad / BridgeScorer file');
#  requirePackage('DBD::ODBC', 'Reading Bridgemate / BridgePad / BridgeScorer file');
    
  $dsn = "driver=Microsoft Access Driver (*.mdb);dbq=$BWSfile";
# READONLY??
  $dbh = DBI->connect("dbi:ODBC:$dsn", 'root', 'rick', {ReadOnly => 0, PrintError => 1});
    
  if (!$dbh) { warn "Database open for $BWSfile failed. Was it a BWS file?\n" . DBI->errstr; }
    
	my ($NSPair,$EWPair);
  my ($section, $rnd, $tbl, $ewpr, $bnum, $nspr, $row, $lb, $hb, $LeadCard, $ID, $Section, $Table,
			$Round, $Board, $PairNS, $PairEW, $Declarer, $NSEW, $Contract, $Result, $Remarks);
	
	# insert missing results into the BWS - N.B. the entries are not db column order!
	my ($input, @Aoflines, $ans, $deflineno, $correction, $col_info, $tbl_info, $tbl, $type, $rv) ;

  $tbl  = 'ReceivedData';
  $type = 'TABLE';

	#$col_info = $dbh->column_info('%', undef, $tbl, undef ) ;
	#my $catalogs = $col_info->fetchall_arrayref([0]);
	#warn "Database table query failed: $sth\n" . $dbh->errstr if $dbh->err; 

	#$col_info = $dbh->column_info(undef, '%', $tbl, undef ) ;
	#my $schemas = $col_info->fetchall_arrayref([1]);
	#warn "Database table query failed: $sth\n" . $dbh->errstr if $dbh->err; 

	   $col_info = $dbh->column_info(undef, undef, $tbl, '%' ) ;
	my $columns = $col_info->fetchall_arrayref([3]);
	warn "Database table query failed: $sth\n" . $dbh->errstr if $dbh->err; 

	   $tbl_info = $dbh->table_info(undef, undef, '%' ) ;
	my $tbls = $tbl_info->fetchall_arrayref([2]);

	if ($opt_d) {
		print "opt_d = $opt_d\n";
	} else {
	print "$tbl Columns :\n",  
	  join ("\n", map {$_->[0]} @$columns), "\n",
	#      "Catalogs :\n",
	#  join ("\n", map {$_->[0]} @$catalogs), 
	#     "Schemas :\n",
	#  join ("\n", map {$_->[0]} @$schemas), 
		 	  "Tables :\n",
		 join("\n", map {$_->[0]} @$tbls),"\n"
	;
	}

	#$rv = $dbh->do( 
	#	"CREATE TABLE Persons (
	#	  PersonID int);"
	#) 
	#or die $dbh->errstr;

	#print "returned value after do=$rv\n";

	# $sth->execute(4, 2) or die $dbh->errstr;

	# $dbh->commit; 

  $dbh->disconnect;

}
	# Check if the opening leads are from the correct hand. The Bridgemates devices
  # do not make this check at the time of data entry.
	#  future enhancement: read the pbn file for this game and store in $phd ...
	#  $bws = leadCheck($sections, $phd, $bsc, $bws) if $bwsHasLeads;

  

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

		# if (! $opt{'quiet'}) {
      print STDERR <<"DONE";
$functionality
requires the $packageName Perl package.
Trying to install this package (and any dependencies) automatically
using the ActivePerl Perl Package Manager (PPM) ...

  Executing: $cmd

Package installation could take a couple of minutes.

DONE
#      }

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

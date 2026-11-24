#!/usr/bin/perl -w
#
# readURL open and read a URL
use LWP::UserAgent;
use HTTP::Request;
use HTTP::Response;
use URI::Heuristic;

# read ACBL Live for Clubs list of club games, which contains a description of each game played by each club.
# New Deal club games are here: https://my.acbl.org/club-results/277004
# Corvallis club online games are here: https://my.acbl.org/club-results/138248
# Content looks like:
#  ...
# <tr>
#  <td data-sort="1624233600">06/21/2021</td>  <--- date
#  <td>#25390 Mid-Valley Open Mon 6:30</td>    <--- club, Open/29er, etc, time
#  <td>PAIRS</td>
#  <td>Online NAP</td>                <-------- special game description, if any
#  <td>Mon Eve</td>
#  <td>9</td>                         <-------- nTables
#  <td>
#  		<a href="/club-results/details/334939">Results</a>  <--- URL to results detail
#     		</td>
# </tr>
# ...

$NDcluburl = "https://my.acbl.org/club-results/277004" ;
$CDBCcluburl = "https://my.acbl.org/club-results/138248" ;
# my $raw_url = shift or die "usage: $0 url date:mm/dd/yyyy\n";
# my $url = URI::Heuristic::uf_urlstr($raw_url);
$| = 1; # to flush the next line
# printf "%s =>\n\t", $url;
my $ua = LWP::UserAgent->new();
$ua->agent("Mozilla-Firefox/113.0.1");
my $req = HTTP::Request->new(GET => $url);
$req->referer("http://acbridge.org");

# my $response = $ua->request($req);
# my ($bytes, $content, $count) ;
# my $content ;
# if ($response->is_error()) {
# 	printf " %s\n", $response->status_line;
# } else {
#	my $count;
#	my $bytes;
# $content = $response->content();
#	$bytes = length $content;
#	$count = ($content =~ tr/\n/\n/);
#	printf "%s (%d lines, %d bytes)\n", $response->title(), $count, $bytes;
# }

# $datestrToFind = shift ; # second arg
$datestrToFind = "08/../2020" ; # second arg
# $datestrToFind = "Championsh" ; # second arg
print "\tLooking for $datestrToFind\n";
($escdatestrToFind = $datestrToFind) =~ s/\//\\\//g ; # add escape for '/' date delimiters

$| = 0; # to NOT flush the next line

#$NDurl       = URI::Heuristic::uf_urlstr($NDcluburl);
#$CDBCurl     = URI::Heuristic::uf_urlstr($CDBCcluburl);
$NDcontent   = getcontent ($NDcluburl,$ua) ;
$CDBCcontent = getcontent ($CDBCcluburl,$ua) ;

my @NDhits   = findGame($escdatestrToFind,$NDcontent) ;
my @CDBChits = findGame($escdatestrToFind,$CDBCcontent) ;
print "ND game(s) on $datestrToFind:\n" if @NDhits;
while (@NDhits) {
	$date = shift @NDhits ;
	$event = shift @NDhits ;
	$rating = shift @NDhits ;
	$ntables = shift @NDhits ;
	print "\tDate: $date\tEvent: $event\tRating: $rating\tTables: $ntables\n";
}
print "CDBC game(s) on $datestrToFind:\n" if @CDBChits;
while (@CDBChits) {
	$date = shift @CDBChits ;
	$event = shift @CDBChits ;
	$rating = shift @CDBChits ;
	$ntables = shift @CDBChits ;
	print "\tDate: $date\tEvent: $event\tRating: $rating\tTables: $ntables\n";
}

# open FOO, ">>foo.txt";
# print FOO $CDBCcontent ;
# print FOO $NDcontent ;
# close FOO ;

sub findGame {
	($escdatestrToFind, $clubcontent) = @_ ;
	my @returnList = () ;
	@arrayOfLines = split "\n", $clubcontent ;
	return if ! $escdatestrToFind or ! $clubcontent ;
	while (@arrayOfLines) {
		$line = shift @arrayOfLines ;
		if ($line =~ /$escdatestrToFind/) {
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline ; # date
#			print "$untaggedline\n"; # date

			$line = shift @arrayOfLines ; # event info
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline ;
#			print "$untaggedline\n"; 

			$line = shift @arrayOfLines ; # PAIRS

			$line = shift @arrayOfLines ; # rating - what we're after "Online NAP" e.g.
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline;
#			print "$untaggedline\n"; 

			$line = shift @arrayOfLines ; # "Mon Eve" , e.g.

			$line = shift @arrayOfLines ; # nTables
			($untaggedline = $line) =~ s/<[^>]*>//gs ;
			$untaggedline  =~ s/  //g ; # remove extra spaces
			push @returnList, $untaggedline;
		}
	}
	return @returnList ;
}

# sub findGame {
# 	($datestrToFind, $clubcontent) = @_ ;
# 	@arrayOfLines = split "\n", $clubcontent ;
# 	while (@arrayOfLines) {
# 		$line = shift @arrayOfLines ;
# 		if ($line =~ /$datestrToFind/) {
# 			($untaggedline = $line) =~ s/<[^>]*>//gs ;
# 			$output .= "$untaggedline\t";
#			print "\tBingo!\n\n";
#			print "$untaggedline\n"; # date
# 			$line = shift @arrayOfLines ; # club day/time desc
# 			($untaggedline = $line) =~ s/<[^>]*>//gs ;
# 			if ( $line =~ m/(\d*9er)/ ) {
# 				$tag99er = $1 ;
# 			} else { $tag99er = '' ;}
# 			$output .= "$untaggedline\t";
#			print "$untaggedline\n"; 
# 			$line = shift @arrayOfLines ; # PAIRS
# 			$line = shift @arrayOfLines ; # gametype - what we're after "Online NAP" e.g.
#			($untaggedline = $line) =~ s/<[^>]*>//gs ;
#			$output .= "$tag99er $untaggedline\t";
#			print "$untaggedline\n"; 
#			$line = shift @arrayOfLines ; # "Mon Eve" , e.g.
#			$line = shift @arrayOfLines ; # nTables
#			($untaggedline = $line) =~ s/<[^>]*>//gs ;
#			$output .= "$untaggedline tables\n";
			
#			print "$untaggedline tables\n"; 
		# } elsif ($line =~ /\d\d\/\d\d\/2\d\d\d/ ) {
		#		($untaggedline = $line) =~ s/<[^>]*>//gs ;
		# 	print "\t Wrong date: $untaggedline\n"; # date
#		}
#	}
#	$output =~ s/  //g ;
#	return $output ;
#}

sub getcontent {
	($url,$ua) = @_ ;
	print "GETting url = $url\n";
	$req = HTTP::Request->new(GET => $url);
	$req->referer("http://acbridge.org");
	$response = $ua->request($req);
	if ($response->is_error()) {
		$| = 1; # to flush the next line
		printf " %s\n", $response->status_line;
		return ; # empty-handed
	} else {
		$content = $response->content();
		# $bytes = length $content;
		# $count = ($content =~ tr/\n/\n/);
		# printf "%s (%d lines, %d bytes)\n", $response->title(), $count, $bytes;
		return $content ;
	}
}

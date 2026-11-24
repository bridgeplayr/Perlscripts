package MyFTP;

use strict;
use warnings;
use parent 'Net::FTP';

# Sidecar storage for our data
my %STATE;

sub new {
    my ($class, $args) = @_;

    die "new() requires a hashref\n" unless ref $args eq 'HASH';
    die "Host is required\n" unless $args->{Host};

    my $host = delete $args->{Host};

    my $self = $class->SUPER::new($host, %$args)
        or die "Cannot connect to $host\n";

    # Initialize our sidecar state
    $STATE{$self} = {
        local_dir => undef,
    };

    return $self;
}

sub lcd {
    my ($self, $dir) = @_;
    die "Local directory '$dir' does not exist\n" unless -d $dir;
    $STATE{$self}{local_dir} = $dir;
    return 1;
}

sub get {
    my ($self, $remote, $local) = @_;

    if (!defined $local) {
        die "lcd() not set\n" unless $STATE{$self}{local_dir};
        $local = "$STATE{$self}{local_dir}/$remote";
    }

    return $self->SUPER::get($remote, $local);
}

sub put {
    my ($self, $local, $remote) = @_;

    if ($STATE{$self}{local_dir} && $local !~ m{^([A-Za-z]:)?/}) {
        $local = "$STATE{$self}{local_dir}/$local";
    }

    if (!defined $remote) {
        ($remote = $local) =~ s{.*[/\\]}{};
    }

    return $self->SUPER::put($local, $remote);
}

# Optional cleanup (not required, but polite)
sub DESTROY {
    my ($self) = @_;
    delete $STATE{$self};
}

1;

package Plugins::PlayTAK::Importer;

# Loaded by the scanner (install.xml <importmodule>) and by Plugin.pm in the server:
# both processes need to know that .tak files are read by Plugins::PlayTAK::Formats::TAK.

use strict;
use warnings;

use Slim::Formats;

use constant HANDLER => 'Plugins::PlayTAK::Formats::TAK';

sub register {
    Slim::Formats->init();
    $Slim::Formats::tagClasses{tak} = HANDLER;
    return 1;
}

sub initPlugin { register() }

sub startScan { return }

1;

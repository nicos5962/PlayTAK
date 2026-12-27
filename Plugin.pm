package Plugins::PlayTAK::Plugin;

use strict;
use warnings;

use base qw(Slim::Plugin::Base);

use Slim::Utils::Log;
use Plugins::PlayTAK::Importer;

my $log = Slim::Utils::Log->addLogCategory({
    category     => 'plugin.playtak',
    defaultLevel => 'WARN',
    description  => 'PLUGIN_PLAYTAK',
});

sub initPlugin {
    my $class = shift;

    Plugins::PlayTAK::Importer->register();
    $log->info('PlayTAK ' . ($class->_pluginDataFor('version') || '') . ': tak handler registered');

    $class->SUPER::initPlugin(@_);
}

sub getDisplayName { 'PLUGIN_PLAYTAK' }

1;

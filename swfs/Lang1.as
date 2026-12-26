class Lang1 { static function main() {
    trace("avm1 language=" + System.capabilities.language + " _level0.$version=" + _level0.$version);
    trace("serverString=" + System.capabilities.serverString.substr(System.capabilities.serverString.indexOf("&L=") + 3, 5));
    trace("Done");
    fscommand("quit", "");
} }

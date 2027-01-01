import BijouCore

// Trying add-ons and ranking rules from Linux comes in M3.
switch Array(CommandLine.arguments.dropFirst()) {
case ["--version"]:
    print(BijouCore.version)
default:
    print("Usage: bijou --version")
}

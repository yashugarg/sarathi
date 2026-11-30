/// Android audio focus / communication mode (NF-17). Features depend on this
/// interface; the real Android implementation arrives with the audio spike.
abstract interface class AudioSession {
  Future<void> activate();
  Future<void> deactivate();
}

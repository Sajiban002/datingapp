
class LastfmConfig {
  LastfmConfig._();

  static const String apiKey = 'YOUR_LASTFM_API_KEY';

  static const String sharedSecret = 'YOUR_LASTFM_SHARED_SECRET';

  static const String apiBase = 'https://ws.audioscrobbler.com/2.0/';

  static bool get hasKey =>
      apiKey.isNotEmpty && apiKey != 'YOUR_LASTFM_API_KEY';
}

import 'package:http/http.dart' as http;

/// Native / VM platform implementation.
/// Uses standard [http.Client] without web browser credentials.
http.Client createPlatformHttpClient() => http.Client();

/// No-op on native platforms.
void configurePlatformClientWithCredentials(http.Client client) {}


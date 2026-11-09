import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

/// Web platform implementation.
/// Creates a [BrowserClient] with `withCredentials = true` to ensure cross-origin
/// requests transmit and receive CloudFront signed cookies and session cookies.
http.Client createPlatformHttpClient() {
  final client = BrowserClient();
  client.withCredentials = true;
  return client;
}

/// Ensures an existing [http.Client] on Web is configured with `withCredentials = true`.
void configurePlatformClientWithCredentials(http.Client client) {
  if (client is BrowserClient) {
    client.withCredentials = true;
  }
}


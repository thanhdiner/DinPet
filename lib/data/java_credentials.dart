import 'package:http/http.dart' as http;

import 'java_credentials_native.dart'
    if (dart.library.js_interop) 'java_credentials_web.dart'
    as platform;

http.Client createJavaClient() => platform.createClient();

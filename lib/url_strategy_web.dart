import 'package:flutter_web_plugins/url_strategy.dart';

/// Bật PathUrlStrategy để loại bỏ dấu `#` trên toàn bộ URL Flutter Web.
void configureDinPetUrlStrategy() {
  usePathUrlStrategy();
}

import '../helpers/app_helper.dart';

import 'package:connectivity_plus/connectivity_plus.dart' as connectivity;
import 'package:getxify/getxify.dart';

class NetworkUtil {
  static Future<bool> checkNetworkConnectivity2() async {
    var connectivityResult = await (connectivity.Connectivity()
        .checkConnectivity());
    return connectivityResult.contains(connectivity.ConnectivityResult.none);
  }

  static Future<bool> isConnected() async {
    final List<connectivity.ConnectivityResult> connectivityResult =
        await (connectivity.Connectivity().checkConnectivity());
    return !connectivityResult.contains(connectivity.ConnectivityResult.none);
  }

  /// Called before each favourites / account / login request. It used to
  /// resolve example.com first (a DNS round trip on every tap, and a false
  /// "no internet" where that name is blocked). The phone's own connectivity
  /// state answers at once; a connection without internet makes the request
  /// itself fail with the server error message.
  static Future<bool> checkInternetConnection() async {
    try {
      return await isConnected();
    } catch (_) {
      // Connectivity unavailable on this device: let the request decide.
      return true;
    }
  }

  static void networkErrorMessage() {
    if (!Get.isSnackbarOpen) {
      Helpers.snackbarForErorr(
        bodyText: 'Sorry, there is no internet connection. Please connect and try again',
      );
    }
  }
}

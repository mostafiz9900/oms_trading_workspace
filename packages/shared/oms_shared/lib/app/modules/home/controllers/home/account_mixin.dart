part of '../home_controller.dart';

/// Drawer account actions for custom_drawer: biometrics, token refresh, logout.
mixin AccountMixin on HomeState {
  Future<bool> enableDisableBiometric() async {
    try {
      // Safely check if user has biometric enabled on backend (defaults to false if null)
      bool isBioUser = userInfo.b ?? false;
      printLog('user info b::: $isBioUser');

      // Step 1: Authenticate before allowing them to change the setting
      final authenticated = await bioCon.authenticate();
      printLog('authenticated::::::: $authenticated');
      if (!authenticated) return false;

      // Step 2: Call backend to update status & update Local GetX State
      if (isBioUser == true) {
        printLog('Disabling Biometric locally and on backend...');

        // Call backend to disable. If the server did not take it, change
        // nothing here (and do not log out): the caller shows the failure.
        if (!await biometricActive(null, false)) return false;

        // Update GetX Controller & Local Storage
        await bioCon.disableBiometric();
        bioCon.forgetOwner();
      } else {
        printLog('Enabling Biometric locally and on backend...');

        // A new key every time: the server logs a key into the account that
        // registered it last, so reusing the phone's key for a second
        // account made fingerprint login open the wrong account.
        final key = Helpers.newBiometricKey(userInfo.id);

        // Call backend to enable. Enabling only on the phone when the server
        // has no key made every later fingerprint login fail. Keep the old
        // key if the server refused the new one.
        if (!await biometricActive(key, true)) return false;
        await StorageService.save(StorageConstants.deviceSecIdKey, key);

        // Update GetX Controller & Local Storage
        await bioCon.enableBiometric();
        await bioCon.rememberOwner(userInfo.id);
      }

      // Step 4: Handle Logout
      // NOTE: Consider removing this unless your app strictly requires
      // a fresh login immediately after toggling biometrics.
      await logout();

      return true;
    } catch (e) {
      printLog('Error in enableDisableBiometric: $e');
      return false;
    }
  }

  /// Secure flow (BiometricConfig.secureMultiAccount): turns fingerprint
  /// login on or off for the signed-in account on this phone only, and
  /// tells the user the outcome itself. One fingerprint prompt; cancelling
  /// changes nothing and shows nothing. The server is changed first, so
  /// the phone never claims a login the server does not know.
  Future<void> toggleSecureBiometric() async {
    if (bioCon.deviceCompromised) {
      Helpers.snackbarForErorr2(
        bodyText: BiometricController.compromisedMessage,
      );
      return;
    }
    final boId = userInfo.userDetail?.boId ?? userInfo.username;
    if (boId == null || boId.isEmpty) {
      Helpers.snackbarForErorr2(
        bodyText: 'Could not read your account. Please log in again.',
      );
      return;
    }
    final existing = bioCon.accountFor(boId);
    try {
      if (existing != null) {
        await bioCon.confirmUser(reason: 'Turn off fingerprint login');
        if (!await _setServerBiometric(null, false)) return;
        await bioCon.removeAccount(boId);
        Helpers.snackBarForSuccess2(
          bodyText: 'Fingerprint login is off for this account.',
        );
      } else {
        if (bioCon.hasMaxAccounts) {
          Helpers.snackbarForErorr2(
            bodyText:
                'Fingerprint login can be on for up to '
                '${BiometricConfig.maxAccounts} accounts on this phone. '
                'Remove one from the fingerprint list on the login screen '
                'first.',
          );
          return;
        }
        // A new key every time: the server logs a key into the account
        // that registered it last.
        final key = Helpers.newBiometricKey(userInfo.id);
        final slot = await bioCon.storeKey(
          key,
          reason: 'Turn on fingerprint login',
        );
        if (!await _setServerBiometric(key, true)) {
          await bioCon.deleteKey(slot);
          return;
        }
        await bioCon.saveAccount(
          BiometricAccount(
            boId: boId,
            slot: slot,
            email: userInfo.email,
            lastUsedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
        Helpers.snackBarForSuccess2(
          bodyText: 'Fingerprint login is on for this account.',
        );
      }
    } on BiometricException catch (e) {
      bioCon.showFailure(e.failure);
      return;
    }
    // Same as the previous flow after a change: sign in again.
    await logout();
  }

  /// Registers / removes the key on the server. False (and the user told)
  /// when it did not take.
  Future<bool> _setServerBiometric(String? key, bool isActive) async {
    if (!await NetworkUtil.checkInternetConnection()) {
      NetworkUtil.networkErrorMessage();
      return false;
    }
    try {
      final res = await homeRepository.biometricActive(key, isActive);
      if (res?.success == true) return true;
      Helpers.snackbarForErorr2(
        bodyText: res?.errorMessage?.isNotEmpty == true
            ? res!.errorMessage!
            : 'Could not update fingerprint login. Please try again.',
      );
    } catch (e) {
      printLog('biometric key update error: $e');
      Helpers.snackbarForErorr2(
        bodyText: 'Could not update fingerprint login. Please try again.',
      );
    }
    return false;
  }

  Future<bool?> refreshTokenIfNeeded() async {
    final res = await homeRepository.refreshTokenIfNeeded(
      watchlistTextEditField.text,
    );
    printLog(res?.success);
    if (res?.success == true) {
      await StorageService.save(StorageConstants.token, res?.data['access']);
      await StorageService.save(
        StorageConstants.refreshToken,
        res?.data['refresh'],
      );
      return true;
    }
    return null;
  }

  Future<bool> biometricActive(String? bioToken, bool isActive) async {
    if (await NetworkUtil.checkInternetConnection()) {
      isCreateFavCat = true;
      update();
      final res = await homeRepository.biometricActive(bioToken, isActive);
      printLog(
        'res?.success biometricActive: ${res?.success}:  ${res?.errorMessage}',
      );
      if (res?.success == true) {
        isCreateFavCat = false;
        update();
        Get.back();
        return true;
      } else {
        isCreateFavCat = false;
        update();
        return false;
      }
    } else {
      NetworkUtil.networkErrorMessage();
      isCreateFavCat = false;
      update();
      return false;
    }
  }

  Future<void> logout() async {
    // Stop any scheduled or in-flight token refresh before awaiting network
    // logout so a late refresh response can never save a fresh token back.
    if (Get.isRegistered<TokenController>()) {
      Get.find<TokenController>().cancelRefresh();
    }
    final refreshToken = await StorageService.read(
      StorageConstants.refreshToken,
    );
    if (refreshToken == null) {
      await _clearLocal();
      return;
    }
    try {
      var response = await homeRepository.logout();
      if (response.success) {
        await _clearLocal();
      } else {
        throw Exception('Logout failed');
      }
    } catch (e) {
      printLog('Logout error: $e');
      await _clearLocal(); // still logout locally on error
    }
  }

  /// Synchronously wipes every user-scoped field, timer, and authenticated
  /// socket owned by this [HomeController] so the previous account's data can
  /// never leak into the outgoing frame or a subsequent login.
  void clearUserSessionState() {
    _sessionGeneration++;
    _orderResponseTimer?.cancel();
    _orderResponseTimer = null;
    _orderListRefreshTimer?.cancel();
    _orderListRefreshTimer = null;
    _inFlightOrderActions.clear();
    _cancelFavPendingWork();

    userInfo = UserProfile();
    isUserInfoLoaded = false;
    userBalanceData = null;
    isUserBalanceLoading = false;

    userOrder = UserOrderModel();
    userOrderList = [];
    orderAlertsList = [];
    orderStatusDetails = OrderStatusDetailsModel();
    isLoadingUserOrder = false;
    isOrderConfirmLoading = false;
    selectedInstrument = 'All';

    favCatList.clear();
    favMarketData.clear();
    favAllMarketData.clear();
    favMarketParseList.clear();
    selectFavCatId = 0;
    selectedTableId = 0;
    loadingFav = false;
    isGetFavCat = false;

    _webSocketService.disconnect(AppConfig.orderConfirmSocketId);
    _webSocketService.disconnect(AppConfig.userBalanceSocketId);
    _socketStatus.remove(AppConfig.orderConfirmSocketId);
    _socketStatus.remove(AppConfig.userBalanceSocketId);
    _socketData.remove(AppConfig.orderConfirmSocketId);
    _socketData.remove(AppConfig.userBalanceSocketId);
    _socketUrls.remove(AppConfig.orderConfirmSocketId);
    _socketUrls.remove(AppConfig.userBalanceSocketId);

    try {
      clearOrderQtyFields();
    } catch (_) {
      // Trade controllers may not be initialized in minimal unit tests.
    }

    update([
      'user_balance_update',
      AppConstants.orderList,
      'order_confirm_btn',
      FavMarketMixin.favListUpdateId,
    ]);
    update();
  }

  Future<void> _clearLocal() async {
    // Release a focused TextField before replacing the Home route. EditableText
    // can notify its controller while FocusManager is completing the change;
    // keep the controller alive until that focus notification has settled.
    FocusManager.instance.primaryFocus?.unfocus();

    await SessionCleanup.clearSession();

    Helpers.snackBarForSuccess2(bodyText: "Logged out successfully");

    // ৩. পুরো রাউট স্ট্যাক ক্লিয়ার করে লগইন পেজে পাঠানো
    Get.offAllNamed(Routes.LOGIN);

    // HomeController belongs to the Home route (without fenix). GetX disposes
    // it when offAllNamed removes that route, after its widgets have unmounted.
  }
}

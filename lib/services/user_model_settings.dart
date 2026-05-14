import 'package:shared_preferences/shared_preferences.dart';

import '../inference_models/app_inference_catalog.dart';

/// Persists selected chat model.
class UserModelSettings {
  static const _keyModelId = 'selected_inference_model_id';

  Future<String> getSelectedModelId() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_keyModelId) ?? AppInferenceCatalog.defaultModelId;
  }

  Future<void> setSelectedModelId(String id) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_keyModelId, id);
  }
}

import 'package:get/get.dart';

String? validateInput(String value, int min, int max, String type) {
  if (value.isEmpty) {
    return "لا يمكن أن يكون فارغًا"; // Cannot be empty
  }
  if (value.length < min) {
    return "يجب أن يكون أكثر من $min حروف"; // Must be more than min
  }
  if (value.length > max) {
    return "يجب أن يكون أقل من $max حروف"; // Must be less than max
  }
  if (type == "email" && !GetUtils.isEmail(value.trim())) {
    return "بريد غير صالح"; // Invalid email
  }
  if (type == "username") {
    if (value.length > 40) {
      return "يجب أن يكون أقل من 40 حرف"; // Must be less than max
    }
    if (value.length < 3) {
      return "يجب أن يكون اكبر من 3 حروف"; // Must be less than max
    }
  }
  if (type == "phone" && !GetUtils.isPhoneNumber(value)) {
    return "رقم هاتف غير صالح"; // Invalid phone number
  }
  return null; // Valid input
}

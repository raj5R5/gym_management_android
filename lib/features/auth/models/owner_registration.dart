String? ownerFullNameError(String? value) {
  final text = (value ?? '').trim();
  return text.isEmpty || text.length > 120
      ? 'Enter your full name (1–120 characters).'
      : null;
}

String? ownerEmailError(String? value) {
  final text = (value ?? '').trim();
  return text.length <= 254 &&
          RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)
      ? null
      : 'Enter a valid email address.';
}

// Mirrors src/modules/auth/auth.validation.js. The backend remains authoritative.
// No strength rules by the owner's choice: any 1–128 characters.
String? ownerPasswordError(String? value) {
  final password = value ?? '';
  if (password.isEmpty) return 'Enter a password.';
  if (password.length > 128) return 'Use at most 128 characters.';
  return null;
}

String? ownerGymNameError(String? value) {
  final text = (value ?? '').trim();
  return text.length < 2 || text.length > 120
      ? 'Enter a gym name with 2–120 characters.'
      : null;
}

String? ownerGymPhoneError(String? value) {
  final phone = (value ?? '').trim();
  if (phone.isEmpty) return null;
  return phone.length >= 7 &&
          phone.length <= 25 &&
          RegExp(r'^\+?[0-9 ()-]+$').hasMatch(phone) &&
          phone.replaceAll(RegExp(r'\D'), '').length >= 7
      ? null
      : 'Enter a valid gym phone number (7–25 characters).';
}

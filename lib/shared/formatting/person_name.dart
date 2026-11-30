/// A person's display name. Members may have only a first name; older
/// records made without a last name stored '.', which is not shown.
String personName(String? firstName, String? lastName) => [firstName, lastName]
    .whereType<String>()
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty && part != '.')
    .join(' ');

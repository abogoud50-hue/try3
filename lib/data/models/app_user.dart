class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.handle,
    required this.colorValue,
    this.bio = '',
    this.avatarUrl,
    this.inactive = false,
  });

  final String id;
  final String name;
  final String handle;
  final int colorValue;
  final String bio;
  final String? avatarUrl;

  /// حساب موقوف مؤقتاً: يظهر باسم «حساب غير نشط» بلا مدة.
  final bool inactive;

  String get initial => name.isEmpty ? '؟' : name.substring(0, 1);
  String get firstName => name.split(' ').first;
}

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.handle,
    required this.colorValue,
    this.bio = '',
  });

  final String id;
  final String name;
  final String handle;
  final int colorValue;
  final String bio;

  String get initial => name.isEmpty ? '؟' : name.substring(0, 1);
  String get firstName => name.split(' ').first;
}

import 'app_user.dart';

class Story {
  const Story({required this.id, required this.text, required this.createdAt});

  final String id;
  final String text;
  final DateTime createdAt;
}

class StoryGroup {
  const StoryGroup({required this.user, required this.items});

  final AppUser user;
  final List<Story> items;
}

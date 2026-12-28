/// A list of albums made by the user.
class CustomList {
  final String id;
  String name;
  String description;
  List<String> albumIds;
  final DateTime createdAt;
  DateTime updatedAt;

  CustomList({
    required this.id,
    required this.name,
    this.description = '',
    List<String>? albumIds,
    DateTime? createdAt,
    DateTime? updatedAt,
  })  : albumIds = albumIds ?? [],
        createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  void cleanupAlbumIds() {
    // Remove nulls, empty strings and invalid IDs
    albumIds.removeWhere((id) => id.isEmpty);
    // Remove duplicates
    albumIds = albumIds.toSet().toList();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'albumIds': albumIds,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CustomList.fromJson(Map<String, dynamic> json) {
    // Lists from old versions can lack their dates.
    DateTime date(String a, String b) =>
        DateTime.tryParse('${json[a] ?? json[b]}') ?? DateTime(1);
    final list = CustomList(
      id: '${json['id']}',
      name: '${json['name'] ?? ''}',
      description: json['description'] ?? '',
      albumIds: List<String>.from(json['albumIds'] ?? []),
      createdAt: date('createdAt', 'created_at'),
      updatedAt: date('updatedAt', 'updated_at'),
    );
    list.cleanupAlbumIds(); // Clean IDs when loading
    return list;
  }
}

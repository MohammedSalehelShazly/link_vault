import 'dart:convert';
import 'package:equatable/equatable.dart';

class LinkItem extends Equatable {
  const LinkItem({
    required this.id,
    required this.url,
    required this.title,
    required this.description,
    required this.category,
    required this.tags,
    this.thumbnailUrl,
    this.thumbnailLocalPath,
    this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String url;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final String? thumbnailUrl;
  final String? thumbnailLocalPath;
  final int? sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get domain {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host.replaceFirst(RegExp(r'^www\.'), '');
  }

  LinkItem copyWith({
    String? id,
    String? url,
    String? title,
    String? description,
    String? category,
    List<String>? tags,
    String? thumbnailUrl,
    bool clearThumbnailUrl = false,
    String? thumbnailLocalPath,
    bool clearThumbnailLocalPath = false,
    int? sortOrder,
    bool clearSortOrder = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return LinkItem(
      id: id ?? this.id,
      url: url ?? this.url,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      tags: tags ?? this.tags,
      thumbnailUrl: clearThumbnailUrl ? null : (thumbnailUrl ?? this.thumbnailUrl),
      thumbnailLocalPath: clearThumbnailLocalPath
          ? null
          : (thumbnailLocalPath ?? this.thumbnailLocalPath),
      sortOrder: clearSortOrder ? null : (sortOrder ?? this.sortOrder),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'url': url,
      'title': title,
      'description': description,
      'category': category,
      'tags': jsonEncode(tags),
      'thumbnail_url': thumbnailUrl,
      'thumbnail_local_path': thumbnailLocalPath,
      'sort_order': sortOrder,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
    };
  }

  factory LinkItem.fromDbMap(Map<String, dynamic> map) {
    List<String> parsedTags = const [];
    final rawTags = map['tags'];
    if (rawTags is String && rawTags.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawTags);
        if (decoded is List) {
          parsedTags = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {
        parsedTags = const [];
      }
    }

    return LinkItem(
      id: map['id'] as String,
      url: map['url'] as String,
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      category: (map['category'] as String?) ?? 'Uncategorized',
      tags: parsedTags,
      thumbnailUrl: map['thumbnail_url'] as String?,
      thumbnailLocalPath: map['thumbnail_local_path'] as String?,
      sortOrder: (map['sort_order'] as num?)?.toInt(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (map['created_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updated_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Map<String, dynamic> toBackupJson({String? thumbnailBase64, String? thumbnailExt}) {
    return {
      'id': id,
      'url': url,
      'title': title,
      'description': description,
      'category': category,
      'tags': tags,
      'thumbnailUrl': thumbnailUrl,
      'thumbnailBase64': thumbnailBase64,
      'thumbnailExt': thumbnailExt,
      'sortOrder': sortOrder,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  @override
  List<Object?> get props => [
        id,
        url,
        title,
        description,
        category,
        tags,
        thumbnailUrl,
        thumbnailLocalPath,
        sortOrder,
        createdAt,
        updatedAt,
      ];
}

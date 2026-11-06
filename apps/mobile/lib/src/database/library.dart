part of 'local_store.dart';

extension LibraryStore on LocalStore {
  Future<List<DeckFolder>> listFolders() async {
    final rows = await _db.query(
      'deck_folders',
      where: 'deleted_at IS NULL',
      orderBy: 'position, name COLLATE NOCASE',
    );
    return rows.map(_folderFromRow).toList(growable: false);
  }

  Future<DeckFolder> createFolder(DeckFolderInput input) async {
    final value = input.normalized();
    final id = _newId;
    await _db.transaction((txn) async {
      final timestamp = _now;
      final position = Sqflite.firstIntValue(
        await txn.rawQuery(
          'SELECT COALESCE(MAX(position), -1) + 1 FROM deck_folders WHERE deleted_at IS NULL',
        ),
      )!;
      final folder = DeckFolder(
        id: id,
        name: value.name,
        icon: value.icon,
        position: position,
        createdAt: timestamp,
        updatedAt: timestamp,
        parentId: value.parentId,
      );
      await txn.insert('deck_folders', {
        'id': id,
        'name': value.name,
        'icon': value.icon,
        'parent_id': value.parentId,
        'position': position,
        'created_at': timestamp,
        'updated_at': timestamp,
      });
      await database.queueChange(txn, 'deck_folder', id, folder.toJson());
    });
    return _folder(id);
  }

  Future<DeckFolder> updateFolder(String id, DeckFolderInput input) async {
    final value = input.normalized();
    await _db.transaction((txn) async {
      final current = await _folderIn(txn, id);
      final folder = DeckFolder(
        id: current.id,
        name: value.name,
        icon: value.icon,
        position: current.position,
        createdAt: current.createdAt,
        updatedAt: _now,
        parentId: current.parentId,
      );
      final count = await txn.update(
        'deck_folders',
        {
          'name': value.name,
          'icon': value.icon,
          'updated_at': folder.updatedAt,
        },
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      if (count == 0) throw const NotFoundException('Folder');
      await database.queueChange(txn, 'deck_folder', id, folder.toJson());
    });
    return _folder(id);
  }

  /// Nests the folder in [parentId], or at the top level when null.
  Future<DeckFolder> moveFolder(String id, String? parentId) async {
    await _db.transaction((txn) async {
      for (var step = parentId; step != null;) {
        if (step == id) {
          throw const ValidationException(
            'FOLDER_INSIDE_ITSELF',
            'A folder cannot be moved into itself.',
          );
        }
        step = (await _folderIn(txn, step)).parentId;
      }
      final current = await _folderIn(txn, id);
      final timestamp = _now;
      await txn.update(
        'deck_folders',
        {'parent_id': parentId, 'updated_at': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      final folder = DeckFolder(
        id: current.id,
        name: current.name,
        icon: current.icon,
        position: current.position,
        createdAt: current.createdAt,
        updatedAt: timestamp,
        parentId: parentId,
      );
      await database.queueChange(txn, 'deck_folder', id, folder.toJson());
    });
    return _folder(id);
  }

  Future<void> deleteFolder(String id) async {
    await _db.transaction((txn) async {
      final folder = await _folderIn(txn, id);
      final timestamp = _now;
      await txn.update(
        'deck_folders',
        {'deleted_at': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      await database.queueChange(
        txn,
        'deck_folder',
        id,
        folder.toJson(),
        deleted: true,
      );
      // Its decks and subfolders move up to its parent instead of being lost.
      final decks = await txn.query(
        'decks',
        where: 'folder_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      for (final row in decks) {
        await txn.update(
          'decks',
          {'folder_id': folder.parentId, 'updated_at': timestamp},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        final deck = _deckFromRow({
          ...row,
          'folder_id': folder.parentId,
          'updated_at': timestamp,
        });
        await database.queueChange(txn, 'deck', deck.id, deck.toJson());
      }
      final subfolders = await txn.query(
        'deck_folders',
        where: 'parent_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      for (final row in subfolders) {
        await txn.update(
          'deck_folders',
          {'parent_id': folder.parentId, 'updated_at': timestamp},
          where: 'id = ?',
          whereArgs: [row['id']],
        );
        final subfolder = _folderFromRow({
          ...row,
          'parent_id': folder.parentId,
          'updated_at': timestamp,
        });
        await database.queueChange(
          txn,
          'deck_folder',
          subfolder.id,
          subfolder.toJson(),
        );
      }
    });
  }

  Future<void> reorderFolders(List<String> ids) async {
    await _db.transaction((txn) async {
      for (var position = 0; position < ids.length; position++) {
        await txn.update(
          'deck_folders',
          {'position': position, 'updated_at': _now},
          where: 'id = ? AND deleted_at IS NULL',
          whereArgs: [ids[position]],
        );
        final folder = await _folderIn(txn, ids[position]);
        await database.queueChange(
          txn,
          'deck_folder',
          folder.id,
          folder.toJson(),
        );
      }
    });
  }

  Future<DeckFolder> _folder(String id) => _folderIn(_db, id);

  Future<DeckFolder> _folderIn(DatabaseExecutor executor, String id) async {
    final rows = await executor.query(
      'deck_folders',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw const NotFoundException('Folder');
    return _folderFromRow(rows.single);
  }

  Future<List<Deck>> listDecks() async {
    final rows = await _db.rawQuery(
      '''SELECT d.*,
        COALESCE(SUM(CASE WHEN c.state = 0 AND c.due <= ? THEN 1 ELSE 0 END), 0) new_count,
        COALESCE(SUM(CASE WHEN c.state IN (1, 3) AND c.due <= ? THEN 1 ELSE 0 END), 0) learning_count,
        COALESCE(SUM(CASE WHEN c.state = 2 AND c.due <= ? THEN 1 ELSE 0 END), 0) due_count,
        COUNT(c.id) total_count
        FROM decks d
        LEFT JOIN cards c ON c.deck_id = d.id AND c.deleted_at IS NULL
        LEFT JOIN notes n ON n.id = c.note_id AND n.deleted_at IS NULL
        WHERE d.deleted_at IS NULL AND (c.id IS NULL OR n.id IS NOT NULL)
        GROUP BY d.id
        ORDER BY d.favorite DESC, d.position, d.name COLLATE NOCASE''',
      [_now, _now, _now],
    );
    return rows.map(_deckFromRow).toList(growable: false);
  }

  Future<Deck> createDeck(DeckInput input) async {
    final value = input.normalized();
    final id = _newId;
    await _db.transaction((txn) async {
      final timestamp = _now;
      final position = Sqflite.firstIntValue(
        await txn.rawQuery(
          'SELECT COALESCE(MAX(position), -1) + 1 FROM decks WHERE folder_id IS ? AND deleted_at IS NULL',
          [value.folderId],
        ),
      )!;
      final deck = Deck(
        id: id,
        name: value.name,
        description: value.description,
        favorite: value.favorite,
        newCardsPerDay: value.newCardsPerDay,
        createdAt: timestamp,
        updatedAt: timestamp,
        folderId: value.folderId,
        icon: value.icon,
        position: position,
      );
      await txn.insert('decks', _deckValues(deck));
      await database.queueChange(txn, 'deck', id, deck.toJson());
    });
    return _deck(id);
  }

  Future<Deck> updateDeck(String id, DeckInput input) async {
    final value = input.normalized();
    await _db.transaction((txn) async {
      final current = await _deckIn(txn, id);
      var position = current.position;
      if (current.folderId != value.folderId) {
        position = Sqflite.firstIntValue(
          await txn.rawQuery(
            'SELECT COALESCE(MAX(position), -1) + 1 FROM decks WHERE folder_id IS ? AND deleted_at IS NULL',
            [value.folderId],
          ),
        )!;
      }
      final deck = Deck(
        id: id,
        name: value.name,
        description: value.description,
        favorite: value.favorite,
        newCardsPerDay: value.newCardsPerDay,
        createdAt: current.createdAt,
        updatedAt: _now,
        folderId: value.folderId,
        icon: value.icon,
        position: position,
      );
      await txn.update(
        'decks',
        _deckValues(deck)..remove('created_at'),
        where: 'id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await database.queueChange(txn, 'deck', id, deck.toJson());
    });
    return _deck(id);
  }

  Future<void> deleteDeck(String id) async {
    await _db.transaction((txn) async {
      final deck = await _deckIn(txn, id);
      final timestamp = _now;
      await txn.update(
        'decks',
        {'deleted_at': timestamp},
        where: 'id = ?',
        whereArgs: [id],
      );
      await database.queueChange(txn, 'deck', id, deck.toJson(), deleted: true);
      final notes = await txn.query(
        'notes',
        where: 'deck_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'notes',
        {'deleted_at': timestamp},
        where: 'deck_id = ?',
        whereArgs: [id],
      );
      for (final note in notes) {
        await database.queueChange(
          txn,
          'note',
          note['id']! as String,
          _noteFromRow({...note, 'deck_name': deck.name}).toJson(),
          deleted: true,
        );
      }
      final cards = await txn.query(
        'cards',
        where: 'deck_id = ? AND deleted_at IS NULL',
        whereArgs: [id],
      );
      await txn.update(
        'cards',
        {'deleted_at': timestamp},
        where: 'deck_id = ?',
        whereArgs: [id],
      );
      for (final card in cards) {
        await database.queueChange(
          txn,
          'card',
          card['id']! as String,
          _cardPayloadFromRow(card),
          deleted: true,
        );
      }
    });
  }

  Future<void> reorderDecks(String? folderId, List<String> ids) async {
    await _db.transaction((txn) async {
      for (var position = 0; position < ids.length; position++) {
        await txn.update(
          'decks',
          {'position': position, 'updated_at': _now},
          where: 'id = ? AND folder_id IS ? AND deleted_at IS NULL',
          whereArgs: [ids[position], folderId],
        );
        final deck = await _deckIn(txn, ids[position]);
        await database.queueChange(txn, 'deck', deck.id, deck.toJson());
      }
    });
  }

  Future<Deck> _deck(String id) => _deckIn(_db, id);

  Future<Deck> _deckIn(DatabaseExecutor executor, String id) async {
    final rows = await executor.query(
      'decks',
      where: 'id = ? AND deleted_at IS NULL',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw const NotFoundException('Deck');
    return _deckFromRow(rows.single);
  }

  /// Whether a language was ever saved, rather than [Settings]'s default.
  Future<bool> hasLanguageSetting() async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: ['language'],
    );
    return rows.isNotEmpty;
  }

  Future<Settings> getSettings() async {
    final rows = await _db.query('settings');
    final values = {
      for (final row in rows) row['key']! as String: row['value']! as String,
    };
    return Settings(
      newCardsPerDay: int.tryParse(values['new_cards_per_day'] ?? '') ?? 20,
      desiredRetention:
          double.tryParse(values['desired_retention'] ?? '') ?? 0.9,
      theme: values['theme'] ?? 'system',
      language: values['language'] ?? 'de',
      aiBaseUrl: values['ai_base_url'] ?? 'https://api.openai.com/v1',
      aiModel: values['ai_model'] ?? 'gpt-4o-mini',
      notificationsEnabled: values['notifications_enabled'] == 'true',
      notificationHour: int.tryParse(values['notification_hour'] ?? '') ?? 18,
      notificationMinute:
          int.tryParse(values['notification_minute'] ?? '') ?? 0,
      notificationSkipWeekends: values['notification_skip_weekends'] == 'true',
    );
  }

  Future<Settings> updateSettings(Settings settings) async {
    final value = settings.normalized();
    await _db.transaction((txn) async {
      for (final entry in value.toValues().entries) {
        await txn.insert('settings', {
          'key': entry.key,
          'value': entry.value,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await database.queueChange(txn, 'setting', entry.key, {
          'key': entry.key,
          'value': entry.value,
        });
      }
    });
    return getSettings();
  }
}

Map<String, Object?> _deckValues(Deck deck) => {
  'id': deck.id,
  'name': deck.name,
  'description': deck.description,
  'favorite': deck.favorite ? 1 : 0,
  'new_cards_per_day': deck.newCardsPerDay,
  'created_at': deck.createdAt,
  'updated_at': deck.updatedAt,
  'folder_id': deck.folderId,
  'icon': deck.icon,
  'position': deck.position,
};

Map<String, Object?> _cardPayloadFromRow(Map<String, Object?> row) => {
  'id': row['id'],
  'noteId': row['note_id'],
  'deckId': row['deck_id'],
  'clozeIndex': row['cloze_index'],
  ..._schedulingFromRow(row).toJson(),
};

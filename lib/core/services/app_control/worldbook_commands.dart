part of 'app_control_service.dart';

extension _WorldBookCommands on AppControlService {
  ControlRecord _bookRecord(WorldBook b) => ControlRecord(b.id, b.name, {
    'name': b.name,
    'description': b.description,
    'enabled': b.enabled,
    'entryCount': b.entries.length,
  }, revision: b.toJson);
  ControlResource _worldBooks() => ControlResource(
    records: () => books.books.map(_bookRecord),
    consequences: (r) => [
      for (final id in books.bindingsUsingBook(r.id))
        'assistant ${assistants.getById(id)?.name ?? id}',
    ],
    save: (id, v, {required adding, required check}) async {
      WorldBook apply(WorldBook b) => b.copyWith(
        name: v['name'],
        description: v['description'],
        enabled: v['enabled'],
      );
      late WorldBook next;
      if (adding) {
        next = apply(WorldBook(id: id));
        await books.addBook(next, beforeCommit: check);
      } else {
        await books.updateBook(id, (b) {
          check();
          return next = apply(b);
        });
      }
      return _bookRecord(next);
    },
    remove: (id, check) => books.deleteBook(id, beforeCommit: check),
  );
  ControlRecord _entryRecord(WorldBookEntry e) =>
      ControlRecord(e.id, e.name, e.toJson());
  WorldBookEntry _patchedEntry(WorldBookEntry e, Fields patch) {
    final next = WorldBookEntry.fromJson({...e.toJson(), ...patch});
    if (next.useRegex) {
      try {
        for (final k in next.keywords) {
          RegExp(k);
        }
      } on FormatException {
        throw const ControlError('Invalid regular expression in keywords.');
      }
    }
    return next;
  }

  ControlResource _bookBindings(String? target) {
    final owner = _assistantId(target);
    ControlRecord record(WorldBook book, bool active) =>
        ControlRecord(book.id, book.name, {'enabled': active});
    return ControlResource(
      scope: {'assistant': owner},
      serialKey: 'worldbook-binding:$owner',
      records: () => books.books.map(
        (b) => record(b, books.isBookActive(b.id, assistantId: owner)),
      ),
      save: (id, v, {required adding, required check}) async {
        final enabled = v['enabled'] as bool;
        late WorldBook book;
        await books.updateActiveBookIds((ids) {
          check();
          book = books.getById(id)!;
          if (enabled && !book.enabled) {
            throw const ControlError(
              'Enable the world book before binding it.',
            );
          }
          return [...ids.where((i) => i != id), if (enabled) id];
        }, assistantId: owner);
        return record(book, enabled);
      },
    );
  }

  ControlResource _entries(String? parent) {
    final id = resolveRecord(_worldBooks().records(), parent).id;
    ControlRecord record(WorldBookEntry e, int index) =>
        ControlRecord(e.id, e.name, {...e.toJson(), 'order': index});
    return ControlResource(
      scope: {'book': id},
      records: () => (books.getById(id)?.entries ?? const <WorldBookEntry>[])
          .indexed
          .map((pair) => record(pair.$2, pair.$1)),
      save: (entryId, patch, {required adding, required check}) async {
        late ControlRecord saved;
        await books.updateBook(id, (b) {
          final entries = List.of(b.entries);
          final previous = adding
              ? entries.length
              : entries.indexWhere((e) => e.id == entryId);
          final at = patch['order'] as int? ?? previous;
          if (at < 0 || at > (adding ? entries.length : entries.length - 1)) {
            throw const ControlError(
              'Order must be a valid position in this book.',
            );
          }
          final original = adding
              ? WorldBookEntry(id: entryId)
              : entries.removeAt(previous);
          final next = _patchedEntry(original, patch);
          entries.insert(at, next);
          saved = record(next, at);
          return b.copyWith(entries: entries);
        }, beforeCommit: check);
        return saved;
      },
      remove: (entryId, check) => books.updateBook(
        id,
        (b) => b.copyWith(
          entries: b.entries.where((e) => e.id != entryId).toList(),
        ),
        beforeCommit: check,
      ),
    );
  }

  Future<ClientToolResult> _batchEntries(
    AppCommand c,
    ToolCallPermission permission,
  ) async {
    final rows = c.options['json'];
    if (rows is! List ||
        rows.isEmpty ||
        rows.length > 100 ||
        c.target != null ||
        c.options.length != 2) {
      throw const ControlError(
        'Supply --book and --json with 1–100 objects; each edit includes its target id or name as target.',
      );
    }
    final book = resolveRecord(_worldBooks().records(), c.options['book']);
    final source = books.getById(book.id)!;
    final adding = c.spec.action == 'add';
    final originalById = {for (final e in source.entries) e.id: e};
    final originalRecords = source.entries.map(_entryRecord).toList();
    final patches = <String, Fields>{};
    final originals = <String, Fields>{};
    final next = <String, WorldBookEntry>{};
    for (final row in rows) {
      if (row is! Map) {
        throw const ControlError('Expected an array of entry objects.');
      }
      final patch = <String, dynamic>{};
      for (final e in row.entries) {
        if (e.key == 'target' && !adding) continue;
        final spec = entryFields[e.key];
        if (spec == null) {
          throw const ControlError(
            'Unknown entry field. Use option names without --.',
          );
        }
        patch[spec.key ?? e.key] = spec.parse(e.key, e.value);
      }
      if (patch.isEmpty ||
          adding && (patch['name'] ?? '').toString().trim().isEmpty) {
        throw const ControlError(
          'Every row needs editable fields and new entries need a name.',
        );
      }
      final old = adding
          ? WorldBookEntry(id: _id())
          : originalById[resolveRecord(originalRecords, row['target']).id]!;
      if (patches.containsKey(old.id)) {
        throw const ControlError('Duplicate target in batch.');
      }
      patches[old.id] = patch;
      originals[old.id] = {
        for (final key in patch.keys) key: old.toJson()[key],
      };
      next[old.id] = _patchedEntry(old, patch);
    }
    final requestedNames = next.values
        .map((e) => e.name.trim().toLowerCase())
        .toSet();
    if (requestedNames.length != next.length ||
        source.entries.any(
          (e) =>
              !next.containsKey(e.id) &&
              requestedNames.contains(e.name.toLowerCase()),
        )) {
      throw const ControlError('Duplicate entry name in this book.');
    }
    if (!adding && rows.length > 1) {
      await permission.authorize(
        needed: true,
        arguments: {
          'object': c.spec.object,
          'action': 'set',
          'target': book.name,
          'effects': ['bulk'],
          'detail': next.values.map((e) => e.name).join(', '),
          'command': _summary(c),
        },
      );
    }
    final signer = await ControlReceipts.signer(settings);
    await books.updateBook(
      book.id,
      (current) {
        return current.copyWith(
          entries: [
            for (final entry in current.entries) next[entry.id] ?? entry,
            if (adding) ...next.values,
          ],
        );
      },
      beforeCommit: () {
        permission.checkAuthorized();
        final current = books.getById(book.id);
        if (current == null ||
            _bookRecord(current).fingerprint != book.fingerprint) {
          throw staleControlTarget;
        }
      },
    );
    final payload = {
      'object': 'entry-batch',
      'conversation': conversationId,
      'book': book.id,
      'added': adding,
      'expected': {
        for (final e in next.values) e.id: _entryRecord(e).fingerprint,
      },
      if (!adding) 'previous': originals,
    };
    return _result(
      c,
      '${adding ? "Added" : "Updated"} ${next.length} entries in "${book.name}" [${book.id}]\n${next.values.map((e) => "${e.name} [${e.id}]").join("\n")}',
      target: book.name,
      facts: ['${next.length}'],
      receipt: {
        'payload': payload,
        'signature': ControlReceipts.signature(signer, payload),
      },
    );
  }

  String _summary(AppCommand c) => AppControlService._summaryCommand(c);

  Future<void> _undoBatch(Fields payload) async {
    await books.initialize();
    await books.updateBook(
      payload['book'],
      (b) {
        final expected = payload['expected'] as Map;
        final byId = {for (final e in b.entries) e.id: e};
        if (expected.entries.any(
          (e) =>
              byId[e.key] == null ||
              _entryRecord(byId[e.key]!).fingerprint != e.value,
        )) {
          throw staleControlTarget;
        }
        return b.copyWith(
          entries: [
            for (final e in b.entries)
              if (!expected.containsKey(e.id))
                e
              else if (payload['added'] != true)
                _patchedEntry(e, Fields.from(payload['previous'][e.id])),
          ],
        );
      },
      beforeCommit: () {
        if (books.getById(payload['book']) == null) throw staleControlTarget;
      },
    );
  }

  Future<ClientToolResult> _bookFile(
    AppCommand c,
    ToolCallPermission permission,
  ) async {
    final export = c.spec.action == 'export',
        path = c.options['file'] as String?;
    final ctx = workspace;
    File? file;
    void checkFile() {
      final state = permission.check();
      final tool = export ? 'write_file' : 'read_file';
      if (ctx == null ||
          ctx.skillsOnly ||
          state.workspaceId != ctx.workspace.id ||
          !(fileToolEnabled?.call(tool) ?? ctx.workspace.isToolEnabled(tool))) {
        throw const ControlError(
          'Enable the workspace file tool in this conversation.',
          'workspace_required',
        );
      }
    }

    Future<File> resolveFile() async {
      checkFile();
      final paths = ctx!.paths;
      if (paths.resolve(path!, cwd: ctx.cwd).zone != WorkspaceZone.workspace) {
        throw const ControlError('File must be inside the bound workspace.');
      }
      final resolved = await paths.resolveReal(path, cwd: ctx.cwd);
      checkFile();
      if (resolved.zone != WorkspaceZone.workspace ||
          paths.isReadOnlyPath(resolved.hostPath) && export) {
        throw const ControlError('File is outside the writable workspace.');
      }
      return File(resolved.hostPath);
    }

    if (path != null) file = await resolveFile();
    if (export) {
      if (file == null) throw const ControlError('Supply --file for export.');
      final r = resolveRecord(_worldBooks().records(), c.target);
      final content = jsonEncode(books.getById(r.id)!.toJson());
      final stat = await file.stat();
      final exists = stat.type != FileSystemEntityType.notFound;
      if (exists) {
        await permission.authorize(
          needed: true,
          validateScope: () {
            try {
              checkFile();
            } on ControlError {
              throw const ToolPermissionException(
                'context_changed',
                'The workspace or its file permissions changed.',
              );
            }
          },
          arguments: {
            'object': 'worldbook',
            'action': 'export',
            'target': path,
            'effects': ['overwrite'],
            'command': _summary(c),
          },
        );
      }
      final dest = file;
      await WorkspaceFileCoordinator.run(dest.path, () async {
        final checked = await resolveFile();
        final now = await checked.stat();
        if (checked.path != dest.path ||
            now.type != stat.type ||
            now.modified != stat.modified ||
            now.size != stat.size) {
          throw staleControlTarget;
        }
        permission.checkAuthorized();
        await dest.parent.create(recursive: true);
        final tmp = File(p.join(dest.parent.path, '.kelivo-${_id()}.tmp'));
        try {
          await tmp.writeAsString(content, flush: true);
          if ((await resolveFile()).path != dest.path) throw staleControlTarget;
          permission.checkAuthorized();
          await tmp.rename(dest.path);
          WorkspaceFileCoordinator.changed(dest.path);
        } finally {
          if (await tmp.exists()) await tmp.delete();
        }
      });
      return _result(
        c,
        'Exported "${r.name}" to $path.',
        target: r.name,
        facts: [path!],
      );
    }
    if ((file == null) == !c.options.containsKey('json')) {
      throw const ControlError('Supply exactly one of --file or --json.');
    }
    dynamic json = c.options['json'];
    if (file != null) {
      if (await FileSystemEntity.type(file.path, followLinks: false) !=
          FileSystemEntityType.file) {
        throw const ControlError(
          'Import requires a regular file inside the workspace.',
        );
      }
      final bytes = await file
          .openRead(0, 512 * 1024 + 1)
          .fold(<int>[], (a, b) => a..addAll(b));
      if (bytes.length > 512 * 1024) {
        throw const ControlError('World book exceeds 512 KiB.');
      }
      json = jsonDecode(utf8.decode(bytes));
    }
    final imported = parseWorldBookImport(json, fileName: path ?? 'World book');
    if (imported == null || imported.book.entries.length > 100) {
      throw const ControlError('Expected a world book with up to 100 entries.');
    }
    final book = imported.book.copyWith(
      id: _id(),
      entries: [for (final e in imported.book.entries) e.copyWith(id: _id())],
    );
    final signer = await ControlReceipts.signer(settings);
    await books.addBook(
      book,
      beforeCommit: () {
        permission.checkAuthorized();
        if (file != null) checkFile();
        if (books.books.any(
          (b) => b.name.toLowerCase() == book.name.toLowerCase(),
        )) {
          throw const ControlError('Book name already exists.');
        }
      },
    );
    final payload = {
      'object': 'worldbook',
      'scope': <String, String>{},
      'id': book.id,
      'added': true,
      'expected': _bookRecord(book).fingerprint,
      'conversation': conversationId,
    };
    return _result(
      c,
      'Imported "${book.name}" [${book.id}]: ${book.entries.length} entries, ${imported.unsupportedEntryCount} unsupported entries disabled.',
      target: book.name,
      facts: ['${book.entries.length}'],
      receipt: {
        'payload': payload,
        'signature': ControlReceipts.signature(signer, payload),
      },
    );
  }
}

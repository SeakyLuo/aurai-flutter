import 'package:sqflite/sqflite.dart';

const callTranscriptSchema = [
  '''CREATE TABLE call_transcripts (
    message_id TEXT NOT NULL REFERENCES messages(id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    mine INTEGER NOT NULL CHECK(mine IN (0,1)),
    text TEXT NOT NULL,
    end_char INTEGER NOT NULL,
    PRIMARY KEY (message_id, position)
  ) WITHOUT ROWID''',
  'CREATE UNIQUE INDEX call_transcript_offset ON call_transcripts(message_id, end_char)',
  // Recall replaces the original message with a system notice in place.
  '''CREATE TRIGGER clear_recalled_call AFTER UPDATE OF kind ON messages
    WHEN NEW.kind = 'system' AND OLD.kind != 'system'
    BEGIN DELETE FROM call_transcripts WHERE message_id = OLD.id; END''',
];

Future<void> migrateCallTranscripts(DatabaseExecutor db) async {
  for (final statement in callTranscriptSchema) {
    await db.execute(statement);
  }
  await db.execute(r'''
    INSERT INTO call_transcripts(message_id, position, mine, text, end_char)
    SELECT m.id, line.key, json_extract(line.value, '$.mine'),
           json_extract(line.value, '$.text'),
           sum(length(json_extract(line.value, '$.text')) + 4)
             OVER (PARTITION BY m.id ORDER BY line.key)
    FROM messages AS m, json_each(m.interactive_json, '$.participation.voiceCall.lines') AS line
    WHERE m.interactive_json IS NOT NULL
  ''');
  await db.execute(r'''
    UPDATE messages SET interactive_json = json_remove(
      json_set(interactive_json, '$.participation.voiceCall.lineCount',
               json_array_length(interactive_json, '$.participation.voiceCall.lines')),
      '$.participation.voiceCall.lines')
    WHERE json_type(interactive_json, '$.participation.voiceCall.lines') = 'array'
  ''');
}

typedef SavedCall = ({String messageId, List<Map<String, Object?>> lines});

void insertCallTranscript(Batch batch, SavedCall call) {
  var end = 0;
  for (final (position, line) in call.lines.indexed) {
    final text = line['text'] as String;
    // readMessage prefixes each line with a newline and either 用户： or AI：.
    end += 4 + text.runes.length;
    batch.insert('call_transcripts', {
      'message_id': call.messageId,
      'position': position,
      'mine': line['mine'] == true ? 1 : 0,
      'text': text,
      'end_char': end,
    });
  }
}

Future<List<Map<String, Object?>>> callLines(
  DatabaseExecutor db,
  String messageId, {
  required int start,
  required int count,
}) async {
  final rows = await db.query(
    'call_transcripts',
    columns: ['mine', 'text'],
    where: 'message_id = ? AND position >= ?',
    whereArgs: [messageId, start],
    orderBy: 'position',
    limit: count,
  );
  return [
    for (final row in rows) {'mine': row['mine'] == 1, 'text': row['text']},
  ];
}

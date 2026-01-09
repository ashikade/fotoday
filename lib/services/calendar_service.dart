import 'package:supabase_flutter/supabase_flutter.dart';

class CalendarService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Category to task_type mapping
  static const Map<String, int> categoryToTaskType = {
    'Personal': 1,
    'Professional': 2,
    'Finance': 3,
    'Health': 4,
  };

  // Task type to category mapping
  static const Map<int, String> taskTypeToCategory = {
    1: 'Personal',
    2: 'Professional',
    3: 'Finance',
    4: 'Health',
  };

  // Category to color code mapping
  static const Map<String, String> categoryToColorCode = {
    'Personal': '#FFB3BA',
    'Professional': '#BAE1FF',
    'Finance': '#FFDFBA',
    'Health': '#BAFFC9',
  };

  /// Save calendar events to Supabase
  Future<void> saveCalendarEvents({
    required String firebaseUid,
    required String email,
    required Map<DateTime, List<Map<String, String>>> events,
  }) async {
    try {
      // Delete all existing events for this user first (to handle updates/deletions)
      await _supabase
          .from('calendar')
          .delete()
          .eq('firebase_uid', firebaseUid);

      // Insert all events
      if (events.isNotEmpty) {
        final List<Map<String, dynamic>> eventsToInsert = [];

        events.forEach((date, eventsList) {
          for (var event in eventsList) {
            final category = event['category'] ?? 'Personal';
            final taskType = categoryToTaskType[category] ?? 1;
            final colorCode = categoryToColorCode[category] ?? '#FFB3BA';
            final isAllDay = event['is_all_day'] == 'true';
            final eventHour = int.tryParse(event['event_hour'] ?? '9') ?? 9;
            final eventMinute = int.tryParse(event['event_minute'] ?? '0') ?? 0;

            eventsToInsert.add({
              'firebase_uid': firebaseUid,
              'email': email,
              'task_date': date.toIso8601String().split('T')[0], // Format as YYYY-MM-DD
              'task_type': taskType,
              'task_description': event['type'] ?? event['title'] ?? '',
              'color_code': colorCode,
              'is_all_day': isAllDay,
              'event_hour': eventHour,
              'event_minute': eventMinute,
            });
          }
        });

        if (eventsToInsert.isNotEmpty) {
          await _supabase.from('calendar').insert(eventsToInsert);
        }
      }
    } catch (e) {
      throw 'Error saving calendar events to Supabase: $e';
    }
  }

  /// Load calendar events from Supabase
  Future<Map<DateTime, List<Map<String, String>>>> loadCalendarEvents({
    required String firebaseUid,
  }) async {
    try {
      final response = await _supabase
          .from('calendar')
          .select()
          .eq('firebase_uid', firebaseUid)
          .order('task_date', ascending: true);

      final Map<DateTime, List<Map<String, String>>> events = {};

      for (var row in response) {
        try {
          final taskDate = DateTime.parse(row['task_date'] as String);
          final normalizedDate = DateTime(taskDate.year, taskDate.month, taskDate.day);
          final taskType = row['task_type'] as int;
          final category = taskTypeToCategory[taskType] ?? 'Personal';

          final event = {
            'title': category,
            'type': row['task_description'] as String? ?? '',
            'category': category,
            'is_all_day': (row['is_all_day'] as bool? ?? false).toString(),
            'event_hour': (row['event_hour'] as int? ?? 9).toString(),
            'event_minute': (row['event_minute'] as int? ?? 0).toString(),
          };

          if (!events.containsKey(normalizedDate)) {
            events[normalizedDate] = [];
          }
          events[normalizedDate]!.add(event);
        } catch (e) {
          print('Error parsing calendar event: $e');
        }
      }

      return events;
    } catch (e) {
      throw 'Error loading calendar events from Supabase: $e';
    }
  }

  /// Delete a specific calendar event
  Future<void> deleteCalendarEvent({
    required String firebaseUid,
    required DateTime taskDate,
    required String taskDescription,
    required int taskType,
  }) async {
    try {
      final dateStr = taskDate.toIso8601String().split('T')[0];
      
      await _supabase
          .from('calendar')
          .delete()
          .eq('firebase_uid', firebaseUid)
          .eq('task_date', dateStr)
          .eq('task_type', taskType)
          .eq('task_description', taskDescription);
    } catch (e) {
      throw 'Error deleting calendar event: $e';
    }
  }

  /// Sync events - save to Supabase
  Future<void> syncEvents({
    required String firebaseUid,
    required String email,
    required Map<DateTime, List<Map<String, String>>> events,
  }) async {
    await saveCalendarEvents(
      firebaseUid: firebaseUid,
      email: email,
      events: events,
    );
  }
}


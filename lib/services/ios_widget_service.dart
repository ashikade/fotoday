import 'package:flutter/services.dart';
import 'dart:io';

class IOSWidgetService {
  static const MethodChannel _channel = MethodChannel('ios_widget_service');

  // Calendar widget: push calendar data to iOS widget
  static Future<void> updateCalendarWidget({
    required Map<String, String> calendarData,
  }) async {
    if (!Platform.isIOS) return;
    
    try {
      await _channel.invokeMethod('updateCalendarWidget', {
        'calendarData': calendarData,
      });
      await refreshAllWidgets();
    } catch (e) {
      // Silent catch to avoid UI disruption if widget extension is unavailable
      print('Error updating calendar widget: $e');
    }
  }

  // Calendar widget: save image path to iOS widget
  static Future<void> saveCalendarImage({
    required String imagePath,
    required double rotation,
    required double scale,
    required double offsetX,
    required double offsetY,
  }) async {
    if (!Platform.isIOS) return;
    
    try {
      await _channel.invokeMethod('saveCalendarImage', {
        'imagePath': imagePath,
        'rotation': rotation,
        'scale': scale,
        'offsetX': offsetX,
        'offsetY': offsetY,
      });
      await refreshAllWidgets();
    } catch (e) {
      print('Error saving calendar image: $e');
    }
  }

  // Refresh All Widgets
  static Future<void> refreshAllWidgets() async {
    if (!Platform.isIOS) return;
    
    try {
      await _channel.invokeMethod('refreshAllWidgets');
    } catch (e) {
      print('Error refreshing widgets: $e');
    }
  }
}


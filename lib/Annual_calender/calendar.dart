import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;
import 'configuration_page.dart';
import '../services/ios_widget_service.dart';
import '../services/calendar_service.dart';
import '../services/notification_service.dart';

class CalendarAll2026 extends StatefulWidget {
  final int? initialMonthIndex;
  final int? initialYear;

  const CalendarAll2026({
    super.key,
    this.initialMonthIndex,
    this.initialYear,
  });

  @override
  State<CalendarAll2026> createState() => _CalendarAll2026State();
}

class _CalendarAll2026State extends State<CalendarAll2026>
    with TickerProviderStateMixin {
  int _currentMonthIndex = 0;
  int _currentYear = 2026;
  late DateTime _selectedDate;
  late AnimationController _progressAnimationController;
  late Animation<double> _progressAnimation;
  bool _isLoading = true;
  bool showFullCalendar = false;
  
  // Store events in a Map
  Map<DateTime, List<Map<String, String>>> events = {};
  
  // Store uploaded image path
  String? _uploadedImagePath;
  final ImagePicker _imagePicker = ImagePicker();
  final CalendarService _calendarService = CalendarService();
  double _imageRotation = 0.0; // Store rotation angle in degrees
  double _imageScale = 1.0; // Store image scale
  Offset _imageOffset = Offset.zero; // Store image position offset
  int _imageVersion = 0; // Version counter to force image reload
  String _imageTimestamp = ''; // Timestamp for cache busting
  Uint8List? _imageBytes; // Store image bytes for Image.memory

  final List<String> months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];

  // Days in month helper
  int _getDaysInMonth(int year, int month) {
    if (month == 2) {
      if (year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)) {
        return 29;
      }
      return 28;
    }
    if ([1, 3, 5, 7, 8, 10, 12].contains(month)) {
      return 31;
    }
    return 30;
  }

  final Map<String, Color> categoryColors = {
    'Personal': Colors.black,
    'Professional': Colors.black,
    'Finance': Colors.black,
    'Health': Colors.black,
  };

  // Get image path (only uploaded image)
  String? _getImagePath(int monthIndex) {
    // Return uploaded image if available
    if (_uploadedImagePath != null && File(_uploadedImagePath!).existsSync()) {
      return _uploadedImagePath;
    }
    return null;
  }

  // Load uploaded image path from SharedPreferences
  Future<void> _loadUploadedImage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? imagePath = prefs.getString('calendar_uploaded_image');
      final double? rotation = prefs.getDouble('calendar_image_rotation');
      final double? scale = prefs.getDouble('calendar_image_scale');
      final double? offsetX = prefs.getDouble('calendar_image_offset_x');
      final double? offsetY = prefs.getDouble('calendar_image_offset_y');
      if (imagePath != null && File(imagePath).existsSync()) {
        // Load image bytes for Image.memory
        final imageFile = File(imagePath);
        final bytes = await imageFile.readAsBytes();
        
        // Clear image cache
        imageCache.clear();
        imageCache.clearLiveImages();
        
        setState(() {
          _uploadedImagePath = imagePath;
          _imageRotation = rotation ?? 0.0;
          _imageScale = scale ?? 1.0;
          _imageOffset = Offset(offsetX ?? 0.0, offsetY ?? 0.0);
          _imageTimestamp = DateTime.now().millisecondsSinceEpoch.toString();
          _imageBytes = bytes;
        });
        debugPrint('Loaded uploaded image: $imagePath');
      } else {
        debugPrint('No valid image found. Path: $imagePath, Exists: ${imagePath != null ? File(imagePath).existsSync() : false}');
      }
    } catch (e) {
      debugPrint('Error loading uploaded image: $e');
    }
  }

  // Save uploaded image path to SharedPreferences
  Future<void> _saveUploadedImage(String imagePath, {double rotation = 0.0, double scale = 1.0, Offset offset = Offset.zero}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('calendar_uploaded_image', imagePath);
      await prefs.setDouble('calendar_image_rotation', rotation);
      await prefs.setDouble('calendar_image_scale', scale);
      await prefs.setDouble('calendar_image_offset_x', offset.dx);
      await prefs.setDouble('calendar_image_offset_y', offset.dy);
      // Load image bytes for Image.memory
      final imageFile = File(imagePath);
      final bytes = await imageFile.readAsBytes();
      
      // Clear image cache
      imageCache.clear();
      imageCache.clearLiveImages();
      
      setState(() {
        _uploadedImagePath = imagePath;
        _imageRotation = rotation;
        _imageScale = scale;
        _imageOffset = offset;
        _imageVersion++; // Increment version to force image reload
        _imageTimestamp = DateTime.now().millisecondsSinceEpoch.toString(); // Update timestamp for cache busting
        _imageBytes = bytes;
      });
      
      // Update iOS widget with image
      if (Platform.isIOS) {
        await IOSWidgetService.saveCalendarImage(
          imagePath: imagePath,
          rotation: rotation,
          scale: scale,
          offsetX: offset.dx,
          offsetY: offset.dy,
        );
      }
      
      debugPrint('Uploaded image path saved: $imagePath');
    } catch (e) {
      debugPrint('Error saving uploaded image path: $e');
    }
  }

  // Show image editor dialog
  Future<void> _showImageEditor(String imagePath) async {
    // Verify the image file exists
    if (!File(imagePath).existsSync()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Image file not found: $imagePath'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }
    
    // Reset to default values for new image (always start fresh)
    double currentRotation = 0.0;
    double currentScale = 1.0;
    Offset currentOffset = Offset.zero;
    
    // Store initial values for gesture tracking
    double initialRotation = currentRotation;
    double initialScale = currentScale;
    Offset initialOffset = currentOffset;
    double initialAngle = 0.0;
    
    // Store the image path in a local variable to ensure it's captured correctly
    final String editorImagePath = imagePath;
    
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                // Header
                Container(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 16),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Adjust Image',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                // Image preview - matching calendar aspect ratio with gesture controls
                Expanded(
                  child: Center(
                    child: Container(
                      width: 280, // Match calendar card max width
                      height: 180, // Match calendar image height
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.black.withValues(alpha: 0.1),
                          width: 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: GestureDetector(
                          onScaleStart: (details) {
                            initialRotation = currentRotation;
                            initialScale = currentScale;
                            initialOffset = currentOffset;
                            
                            // Calculate initial angle for rotation (relative to center of image)
                            if (details.pointerCount == 2) {
                              final Offset center = Offset(140, 90); // Center of 280x180 box
                              final Offset focalRelative = details.localFocalPoint - center;
                              if (focalRelative.dx != 0 || focalRelative.dy != 0) {
                                initialAngle = math.atan2(focalRelative.dy, focalRelative.dx);
                              }
                            }
                          },
                          onScaleUpdate: (details) {
                            setModalState(() {
                              if (details.pointerCount == 1) {
                                // Single finger: Pan (move) the image
                                currentOffset = Offset(
                                  (initialOffset.dx + details.focalPointDelta.dx).clamp(-140.0, 140.0),
                                  (initialOffset.dy + details.focalPointDelta.dy).clamp(-90.0, 90.0),
                                );
                              } else if (details.pointerCount == 2) {
                                // Two fingers: Scale, rotate, and pan
                                // Scale (pinch to zoom)
                                currentScale = (initialScale * details.scale).clamp(0.5, 3.0);
                                
                                // Rotation - calculate angle change from focal point movement relative to center
                                final Offset center = Offset(140, 90); // Center of 280x180 box
                                final Offset focalRelative = details.localFocalPoint - center;
                                if (focalRelative.dx != 0 || focalRelative.dy != 0) {
                                  final double currentAngle = math.atan2(focalRelative.dy, focalRelative.dx);
                                  final double angleDelta = (currentAngle - initialAngle) * 180 / math.pi;
                                  currentRotation = (initialRotation + angleDelta) % 360;
                                }
                                
                                // Panning with two fingers
                                currentOffset = Offset(
                                  (initialOffset.dx + details.focalPointDelta.dx).clamp(-140.0, 140.0),
                                  (initialOffset.dy + details.focalPointDelta.dy).clamp(-90.0, 90.0),
                                );
                              }
                            });
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            clipBehavior: Clip.hardEdge,
                            children: [
                              // Background to show bounds
                              Container(
                                color: Colors.grey[100],
                              ),
                              // Image with transformations - order: translate -> scale -> rotate
                              // Show whole image that can be adjusted
                              Center(
                                child: Transform.translate(
                                  offset: currentOffset,
                                  child: Transform.scale(
                                    scale: currentScale,
                                    child: Transform.rotate(
                                      angle: currentRotation * math.pi / 180,
                                      child: Image.file(
                                        File(editorImagePath),
                                        fit: BoxFit.contain, // Show whole image that can be adjusted
                                        alignment: Alignment.center,
                                        width: 280,
                                        height: 180,
                                        errorBuilder: (context, error, stackTrace) {
                                          return Container(
                                            color: Colors.grey[200],
                                            child: Icon(
                                              Icons.image_not_supported,
                                              size: 40,
                                              color: Colors.grey[400],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Instructions and action buttons
                Container(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    children: [
                      Text(
                        'Use gestures to adjust:\n• Drag with one finger to move\n• Pinch with two fingers to zoom\n• Rotate with two fingers',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.black54,
                          height: 1.5,
                        ),
                      ),
                      SizedBox(height: 24),
                      // Action buttons
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                side: BorderSide(color: Colors.black, width: 1.5),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                'Cancel',
                                style: TextStyle(
                                  color: Colors.black87,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(width: 16),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () async {
                                try {
                                  // Delete old image if it exists
                                  if (_uploadedImagePath != null && File(_uploadedImagePath!).existsSync()) {
                                    try {
                                      await File(_uploadedImagePath!).delete();
                                      debugPrint('Deleted old image: $_uploadedImagePath');
                                    } catch (e) {
                                      debugPrint('Error deleting old image: $e');
                                      // Continue even if deletion fails
                                    }
                                  }
                                  
                                  // Save original image without rotation (transformations applied in UI only)
                                  final Directory appDir = await getApplicationDocumentsDirectory();
                                  final String fileName = 'calendar_image_${_currentYear}_${_currentMonthIndex + 1}.jpg';
                                  final String savedImagePath = '${appDir.path}/$fileName';
                                  
                                  // Delete the new file if it already exists
                                  if (File(savedImagePath).existsSync()) {
                                    await File(savedImagePath).delete();
                                  }
                                  
                                  // Use the editor image path (the one being edited)
                                  await File(editorImagePath).copy(savedImagePath);
                                  
                                  // Verify the file was copied successfully and is readable
                                  if (!File(savedImagePath).existsSync()) {
                                    throw 'Failed to save image file';
                                  }
                                  
                                  // Wait a brief moment to ensure file system has flushed
                                  await Future.delayed(Duration(milliseconds: 50));
                                  
                                  // Verify file is readable
                                  final file = File(savedImagePath);
                                  if (await file.length() == 0) {
                                    throw 'Image file is empty';
                                  }
                                  
                                  // Save transformations (rotation, scale, offset) to be applied in UI
                                  await _saveUploadedImage(
                                    savedImagePath, 
                                    rotation: currentRotation,
                                    scale: currentScale,
                                    offset: currentOffset,
                                  );
                                  
                                  // Close dialog
                                  Navigator.pop(context);
                                  
                                  // Clear cache and force rebuild immediately
                                  if (mounted) {
                                    imageCache.clear();
                                    imageCache.clearLiveImages();
                                    
                                    // Reload image bytes
                                    final imageFile = File(savedImagePath);
                                    final bytes = await imageFile.readAsBytes();
                                    
                                    setState(() {
                                      _imageVersion++;
                                      _imageTimestamp = DateTime.now().millisecondsSinceEpoch.toString();
                                      _imageBytes = bytes;
                                    });
                                    
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Image adjusted and saved!'),
                                        backgroundColor: Colors.black,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Error adjusting image: $e'),
                                        backgroundColor: Colors.red,
                                      ),
                                    );
                                  }
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white,
                                padding: EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: Text(
                                'Save',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Pick and save image
  Future<void> _pickImage() async {
    try {
      // Show bottom sheet to choose camera or gallery
      final dynamic source = await showModalBottomSheet<dynamic>(
        context: context,
        backgroundColor: Colors.transparent,
        builder: (context) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: EdgeInsets.only(top: 12, bottom: 16),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Icon(Icons.camera_alt, color: Colors.black87),
                title: Text('Camera', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w500)),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: Icon(Icons.photo_library, color: Colors.black87),
                title: Text('Gallery', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.w500)),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
              // Add option to remove existing image
              if (_uploadedImagePath != null && File(_uploadedImagePath!).existsSync())
                ListTile(
                  leading: Icon(Icons.delete_outline, color: Colors.red[700]),
                  title: Text('Remove Current Image', style: TextStyle(color: Colors.red[700], fontWeight: FontWeight.w500)),
                  onTap: () => Navigator.pop(context, 'remove'),
              ),
              SizedBox(height: 16),
            ],
          ),
        ),
      );

      if (source == null) return;
      
      // Handle remove image option
      if (source == 'remove') {
        await _removeImage();
        return;
      }

      // source should be ImageSource at this point
      if (source is! ImageSource) return;

      try {
        final XFile? image = await _imagePicker.pickImage(
          source: source,
          imageQuality: 85,
        );

        if (image != null) {
          // Delete old temp file if it exists
          try {
            final Directory appDir = await getApplicationDocumentsDirectory();
            final String tempImagePath = '${appDir.path}/calendar_image_temp.jpg';
            if (File(tempImagePath).existsSync()) {
              await File(tempImagePath).delete();
              debugPrint('Deleted old temp image');
            }
          } catch (e) {
            debugPrint('Error deleting temp image: $e');
          }
          
          // Save the picked image temporarily with a unique name to avoid caching issues
          final Directory appDir = await getApplicationDocumentsDirectory();
          final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
          final String fileName = 'calendar_image_temp_$timestamp.jpg';
          final String tempImagePath = '${appDir.path}/$fileName';
          
          // Copy the new image
          await File(image.path).copy(tempImagePath);
          debugPrint('Saved new temp image: $tempImagePath');
          
          // Verify the file was created
          if (!File(tempImagePath).existsSync()) {
            throw 'Failed to save temporary image';
          }
          
          // Show image editor to adjust - start with fresh image
          await _showImageEditor(tempImagePath);
          
          // Clean up old temp files after a delay (keep the current one)
          Future.delayed(Duration(seconds: 5), () async {
            try {
              final Directory appDir = await getApplicationDocumentsDirectory();
              final dir = Directory(appDir.path);
              final files = dir.listSync();
              for (var file in files) {
                if (file is File && file.path.contains('calendar_image_temp_') && file.path != tempImagePath) {
                  await file.delete();
                  debugPrint('Cleaned up old temp file: ${file.path}');
                }
              }
            } catch (e) {
              debugPrint('Error cleaning up temp files: $e');
            }
          });
        }
      } catch (e) {
        // Handle specific image picker errors
        String errorMessage = 'Error selecting image';
        if (e.toString().contains('camera') || e.toString().contains('Camera')) {
          errorMessage = 'Camera is not available on this device or permission was denied. Please use Gallery instead.';
        } else if (e.toString().contains('permission') || e.toString().contains('Permission')) {
          errorMessage = 'Permission denied. Please enable camera/photo access in Settings.';
        } else {
          errorMessage = 'Error selecting image: ${e.toString()}';
        }
        
        debugPrint('Error picking image: $e');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: Colors.red,
              duration: Duration(seconds: 4),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error in _pickImage: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error uploading image: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  // Remove current image
  Future<void> _removeImage() async {
    try {
      // Delete the image file
      if (_uploadedImagePath != null && File(_uploadedImagePath!).existsSync()) {
        await File(_uploadedImagePath!).delete();
        debugPrint('Deleted image: $_uploadedImagePath');
      }
      
      // Clear from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('calendar_uploaded_image');
      await prefs.remove('calendar_image_rotation');
      await prefs.remove('calendar_image_scale');
      await prefs.remove('calendar_image_offset_x');
      await prefs.remove('calendar_image_offset_y');
      
      // Clear image cache
      imageCache.clear();
      imageCache.clearLiveImages();
      
      // Update state
      setState(() {
        _uploadedImagePath = null;
        _imageRotation = 0.0;
        _imageScale = 1.0;
        _imageOffset = Offset.zero;
        _imageVersion++; // Increment version to force UI update
        _imageTimestamp = DateTime.now().millisecondsSinceEpoch.toString();
        _imageBytes = null;
      });
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Image removed successfully'),
            backgroundColor: Colors.black,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error removing image: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error removing image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }



  @override
  void initState() {
    super.initState();
    
    if (widget.initialMonthIndex != null) {
      _currentMonthIndex = widget.initialMonthIndex!;
    } else {
      _currentMonthIndex = DateTime.now().month - 1;
    }
    
    if (widget.initialYear != null) {
      _currentYear = widget.initialYear!;
    } else {
      final now = DateTime.now();
      _currentYear = now.year;
    }
    
    _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);

    // Load events from Supabase and uploaded image from SharedPreferences
    _loadEventsFromSupabase();
    _loadUploadedImage();

    // Initialize progress animation (75% complete)
    _progressAnimationController = AnimationController(
      duration: Duration(seconds: 2),
      vsync: this,
    );
    _progressAnimation = Tween<double>(
      begin: 0.0,
      end: 0.75,
    ).animate(CurvedAnimation(
      parent: _progressAnimationController,
      curve: Curves.easeInOut,
    ));
    
    _progressAnimationController.forward();
    
    _loadPremiumStatus();
  }

  // Load events from Supabase
  Future<void> _loadEventsFromSupabase() async {
    try {
      final firebaseUser = firebase_auth.FirebaseAuth.instance.currentUser;
      if (firebaseUser == null) {
        debugPrint('No Firebase user found, loading from SharedPreferences as fallback');
        await _loadEventsFromSharedPreferences();
        return;
      }

      final loadedEvents = await _calendarService.loadCalendarEvents(
        firebaseUid: firebaseUser.uid,
      );

      setState(() {
        events = loadedEvents;
      });

      // Also save to SharedPreferences as backup
      await _saveEventsToSharedPreferences();
      
      debugPrint('Loaded ${events.length} event dates from Supabase');
      
      // Reschedule notifications after loading events
      _rescheduleAllNotifications();
    } catch (e) {
      debugPrint('Error loading events from Supabase: $e');
      // Fallback to SharedPreferences if Supabase fails
      await _loadEventsFromSharedPreferences();
      // Reschedule notifications after loading from SharedPreferences
      _rescheduleAllNotifications();
    }
  }

  // Load events from SharedPreferences (fallback)
  Future<void> _loadEventsFromSharedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? savedEventsData = prefs.getString('calendar_events');
      
      if (savedEventsData != null && savedEventsData.isNotEmpty) {
        final Map<String, dynamic> decodedEvents = json.decode(savedEventsData);
        events.clear();
        
        decodedEvents.forEach((dateStr, eventsList) {
          try {
            final date = normalizeDate(DateTime.parse(dateStr));
            events[date] = List<Map<String, String>>.from(
                eventsList.map((e) => Map<String, String>.from(e)));
          } catch (e) {
            debugPrint('Error parsing date in events: $dateStr - $e');
          }
        });
        
        if (mounted) {
          setState(() {});
        }
      }
      
      // Reschedule notifications after loading from SharedPreferences
      _rescheduleAllNotifications();
    } catch (e) {
      debugPrint('Error loading saved events: $e');
    }
  }

  // Save events to SharedPreferences (backup)
  Future<void> _saveEventsToSharedPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final Map<String, dynamic> serializedEvents = {};
      events.forEach((date, eventsList) {
        final dateKey = date.toIso8601String();
        serializedEvents[dateKey] = eventsList;
      });
      final String eventsJson = json.encode(serializedEvents);
      await prefs.setString('calendar_events', eventsJson);
    } catch (e) {
      debugPrint('Error saving events to SharedPreferences: $e');
    }
  }

  // Save events to Supabase and SharedPreferences
  Future<void> _saveEvents() async {
    try {
      final firebaseUser = firebase_auth.FirebaseAuth.instance.currentUser;
      
      // Save to Supabase only if user is logged in (not guest)
      if (firebaseUser != null && firebaseUser.email != null) {
        try {
          await _calendarService.saveCalendarEvents(
            firebaseUid: firebaseUser.uid,
            email: firebaseUser.email!,
            events: events,
          );
          debugPrint('Events saved to Supabase successfully');
        } catch (e) {
          debugPrint('Error saving to Supabase: $e');
          // Continue to save to SharedPreferences as backup
        }
      } else {
        // Guest user - only save to SharedPreferences
        debugPrint('Guest user - saving to SharedPreferences only');
      }

      // Always save to SharedPreferences as backup (for both logged in and guest users)
      await _saveEventsToSharedPreferences();
      
      // Create simplified calendar data for widget (date -> category mapping)
      final Map<String, String> calendarDataForWidget = {};
      events.forEach((date, eventsList) {
        if (eventsList.isNotEmpty) {
          // Format date as "YYYY-MM-DD" for widget compatibility
          final dateStr = "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
          // Use the category of the first event for that date
          final category = eventsList.first['category'] ?? 'Personal';
          calendarDataForWidget[dateStr] = category;
        }
      });
      
      // Update iOS widget
      if (Platform.isIOS) {
        await IOSWidgetService.updateCalendarWidget(calendarData: calendarDataForWidget);
      }
      
      debugPrint('Events saved successfully');
    } catch (e) {
      debugPrint('Error saving events: $e');
    }
  }

  @override
  void dispose() {
    _progressAnimationController.dispose();
    super.dispose();
  }

  Future<void> _loadPremiumStatus() async {
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _previousMonth() {
    setState(() {
      if (_currentMonthIndex > 0) {
        _currentMonthIndex--;
      } else {
        _currentMonthIndex = 11;
        _currentYear--;
      }
      _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      if (_currentMonthIndex < 11) {
        _currentMonthIndex++;
      } else {
        _currentMonthIndex = 0;
        _currentYear++;
      }
      _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);
    });
  }

  DateTime normalizeDate(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  List<Map<String, String>> getEventsForDay(DateTime date) {
    final normalizedDate = normalizeDate(date);
    if (events.containsKey(normalizedDate)) {
      return events[normalizedDate] ?? [];
    }
    return [];
  }

  Widget _buildCalendarGrid() {
    final monthNumber = _currentMonthIndex + 1;
    final firstDay = DateTime(_currentYear, monthNumber, 1);
    final offset = firstDay.weekday % 7;
    final daysInMonth = _getDaysInMonth(_currentYear, monthNumber);

    return GridView.builder(
      shrinkWrap: true,
      physics: NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
        childAspectRatio: 1,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: 42,
      itemBuilder: (context, index) {
        final adjustedIndex = index - offset;

        if (adjustedIndex < 0 || adjustedIndex >= daysInMonth) {
          return SizedBox();
        }

        final day = adjustedIndex + 1;
        final date = normalizeDate(DateTime(_currentYear, monthNumber, day));
        final isToday = date.year == DateTime.now().year &&
            date.month == DateTime.now().month &&
            date.day == DateTime.now().day;

        final dayEvents = getEventsForDay(date);
        Color? backgroundColor = Colors.white;

        if (dayEvents.isNotEmpty) {
          backgroundColor = Colors.black;
        } else if (isToday) {
          backgroundColor = Colors.black.withValues(alpha: 0.1);
        }

        return InkWell(
          onTap: () {
            setState(() {
              _selectedDate = date;
            });
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _showEventDialog();
            });
          },
          borderRadius: BorderRadius.circular(8),
          child: Container(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.grey.shade300,
                width: 1,
              ),
            ),
            child: Center(
              child: Text(
                '$day',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                  color: backgroundColor == Colors.white
                      ? Colors.black87
                      : Colors.white,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showEventDialog() {
    final minDate = DateTime(_currentYear, 1, 1);
    final maxDate = DateTime(_currentYear, 12, 31);
    
    DateTime validatedSelectedDate;
    if (_selectedDate.isBefore(minDate)) {
      validatedSelectedDate = minDate;
      setState(() {
        _selectedDate = validatedSelectedDate;
      });
    } else if (_selectedDate.isAfter(maxDate)) {
      validatedSelectedDate = maxDate;
      setState(() {
        _selectedDate = validatedSelectedDate;
      });
    } else {
      validatedSelectedDate = _selectedDate;
    }
    
    DateTime selectedDate = validatedSelectedDate;
    final typeController = TextEditingController();
    String selectedCategory = 'Personal';
    TimeOfDay eventTime = TimeOfDay.now();
    bool isAllDay = false;
    
    // Capture widget's context before opening dialog
    final widgetContext = context;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) {
          return AnimatedContainer(
            duration: Duration(milliseconds: 20),
            curve: Curves.easeInOut,
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: Offset(0, -2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(24),
                      topRight: Radius.circular(24),
                    ),
                  ),
                  padding: EdgeInsets.fromLTRB(20, 16, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'New Event',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close, color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                      SizedBox(height: 8),
                      Text(
                        '${selectedDate.day} ${months[selectedDate.month - 1]} ${selectedDate.year}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.all(20),
                    children: [
                      // Date picker card
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Date',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 12),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () async {
                                  final DateTime? picked = await showDatePicker(
                                    context: context,
                                    initialDate: selectedDate,
                                    firstDate: DateTime(_currentYear, 1, 1),
                                    lastDate: DateTime(_currentYear, 12, 31),
                                    builder: (context, child) {
                                      return Theme(
                                        data: Theme.of(context).copyWith(
                                          colorScheme: ColorScheme.light(
                                            primary: Colors.black,
                                          ),
                                        ),
                                        child: child!,
                                      );
                                    },
                                  );
                                  if (picked != null) {
                                    setModalState(() {
                                      selectedDate = picked;
                                    });
                                  }
                                },
                                child: Container(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.grey.shade300),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.calendar_today,
                                        color: Colors.black87,
                                        size: 20,
                                      ),
                                      SizedBox(width: 12),
                                      Text(
                                        '${selectedDate.day} ${months[selectedDate.month - 1]} ${selectedDate.year}',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      Spacer(),
                                      Text(
                                        "Change",
                                        style: TextStyle(
                                          color: Colors.black87,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Event Details',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 12),
                              TextField(
                                controller: typeController,
                                style: TextStyle(fontSize: 16),
                                decoration: InputDecoration(
                                  hintText: 'Event description',
                                  hintStyle: TextStyle(color: Colors.grey.shade400),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: BorderSide(color: Colors.grey.shade300),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    borderSide: BorderSide(
                                        color: Colors.black, width: 2),
                                  ),
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 14),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Category',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                ),
                              ),
                              SizedBox(height: 12),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: Colors.grey.shade300),
                                ),
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      value: selectedCategory,
                                      icon: Icon(Icons.arrow_drop_down),
                                      iconSize: 24,
                                      elevation: 16,
                                      style: TextStyle(
                                        color: Colors.black87,
                                        fontSize: 16,
                                      ),
                                      onChanged: (String? newValue) {
                                        setModalState(() {
                                          selectedCategory = newValue!;
                                        });
                                      },
                                      items: categoryColors.keys
                                          .map<DropdownMenuItem<String>>(
                                              (String value) {
                                        return DropdownMenuItem<String>(
                                          value: value,
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 16,
                                                height: 16,
                                                decoration: BoxDecoration(
                                                  color: Colors.black,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              SizedBox(width: 12),
                                              Text(value),
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SizedBox(height: 16),
                      Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: Colors.grey.shade200),
                        ),
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Time',
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 14,
                                ),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(
                                  "All Day Event",
                                  style: TextStyle(
                                      fontWeight: FontWeight.w500, fontSize: 16),
                                ),
                                value: isAllDay,
                                activeThumbColor: Colors.black,
                                onChanged: (value) {
                                  setModalState(() {
                                    isAllDay = value;
                                  });
                                },
                              ),
                              if (!isAllDay)
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () async {
                                    final TimeOfDay? picked = await showTimePicker(
                                      context: context,
                                      initialTime: eventTime,
                                      builder: (context, child) {
                                        return Theme(
                                          data: Theme.of(context).copyWith(
                                            colorScheme: ColorScheme.light(
                                              primary: Colors.black,
                                            ),
                                          ),
                                          child: child!,
                                        );
                                      },
                                    );
                                    if (picked != null) {
                                      setModalState(() {
                                        eventTime = picked;
                                      });
                                    }
                                  },
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.grey.shade300),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.access_time,
                                          color: Colors.black87,
                                          size: 20,
                                        ),
                                        SizedBox(width: 12),
                                        Text(
                                          eventTime.format(context),
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Spacer(),
                                        Text(
                                          "Change",
                                          style: TextStyle(
                                            color: Colors.black87,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 10,
                        offset: Offset(0, -5),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: () async {
                      if (typeController.text.trim().isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            behavior: SnackBarBehavior.floating,
                            margin: EdgeInsets.only(bottom: 10, left: 10, right: 10),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8)),
                            backgroundColor: Colors.red.shade400,
                            content: Row(
                              children: [
                                Icon(Icons.error_outline, color: Colors.white),
                                SizedBox(width: 10),
                                Text(
                                  'Please enter an event description',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                        );
                        return;
                      }

                      try {
                        // Capture values before closing dialog
                        final eventDescription = typeController.text.trim();
                        final savedCategory = selectedCategory;
                        final savedIsAllDay = isAllDay;
                        final savedEventTime = eventTime;
                        final savedSelectedDate = selectedDate;
                        
                        final eventData = {
                          'title': savedCategory,
                          'type': eventDescription,
                          'category': savedCategory,
                          'is_all_day': savedIsAllDay.toString(),
                          'event_hour': savedIsAllDay ? '9' : savedEventTime.hour.toString(),
                          'event_minute': savedIsAllDay ? '0' : savedEventTime.minute.toString(),
                        };

                        final normalizedDate = normalizeDate(savedSelectedDate);
                        
                        // Update events map
                        if (!events.containsKey(normalizedDate)) {
                          events[normalizedDate] = [];
                        }
                        events[normalizedDate]!.add(eventData);

                        // Close dialog first to prevent multiple taps
                        Navigator.pop(context);

                        // Update state after closing dialog
                        if (mounted) {
                          setState(() {
                            showFullCalendar = true;
                            _currentMonthIndex = savedSelectedDate.month - 1;
                            _currentYear = savedSelectedDate.year;
                          });
                        }

                        // Schedule notification for the event
                        await _scheduleEventNotification(
                          eventDate: normalizedDate,
                          eventData: eventData,
                        );

                        // Save events to Supabase and SharedPreferences (await to ensure it completes)
                        await _saveEvents();

                        // Show success message using widget's context
                        if (mounted) {
                          ScaffoldMessenger.of(widgetContext).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              margin: EdgeInsets.only(bottom: 10, left: 10, right: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                              backgroundColor: Colors.black,
                              content: Row(
                                children: [
                                  Icon(Icons.check_circle, color: Colors.white),
                                  SizedBox(width: 10),
                                  Text(
                                    savedIsAllDay
                                        ? 'All-day event added'
                                        : 'Event added for ${savedEventTime.format(widgetContext)}',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ],
                              ),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        }
                      } catch (e) {
                        debugPrint('Error saving event: $e');
                        Navigator.pop(context); // Close dialog even on error
                        if (mounted) {
                          ScaffoldMessenger.of(widgetContext).showSnackBar(
                            SnackBar(
                              behavior: SnackBarBehavior.floating,
                              margin: EdgeInsets.only(bottom: 10, left: 10, right: 10),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8)),
                              backgroundColor: Colors.red.shade400,
                              content: Row(
                                children: [
                                  Icon(Icons.error_outline, color: Colors.white),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Error saving event. Please try again.',
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                ],
                              ),
                              duration: Duration(seconds: 3),
                            ),
                          );
                        }
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: EdgeInsets.symmetric(vertical: 16),
                    ),
                    child: Text(
                      'Save Event',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Helper method to format time to 12-hour format with AM/PM
  String _formatTime12Hour(Map<String, String> event) {
    if (event['is_all_day'] == 'true') {
      return 'All day';
    }

    int hour = int.tryParse(event['event_hour'] ?? '9') ?? 9;
    int minute = int.tryParse(event['event_minute'] ?? '0') ?? 0;
    String period = hour >= 12 ? 'PM' : 'AM';

    // Convert to 12-hour format
    hour = hour > 12 ? hour - 12 : (hour == 0 ? 12 : hour);

    return '$hour:${minute.toString().padLeft(2, '0')} $period';
  }

  // Schedule notification for an event
  Future<void> _scheduleEventNotification({
    required DateTime eventDate,
    required Map<String, String> eventData,
  }) async {
    try {
      final notificationService = NotificationService();
      
      if (!notificationService.notificationsEnabled) {
        debugPrint('Notifications are disabled');
        return;
      }

      final isAllDay = eventData['is_all_day'] == 'true';
      final eventDescription = eventData['type'] ?? '';
      final category = eventData['category'] ?? 'Personal';
      
      // Generate unique notification ID based on event date and description
      final notificationId = (eventDate.millisecondsSinceEpoch + eventDescription.hashCode) % 100000;
      
      if (isAllDay) {
        // Schedule for 9 AM on the event date
        await notificationService.scheduleAllDayEventNotification(
          notificationId: notificationId,
          title: category,
          body: eventDescription.isEmpty ? 'All-day event' : eventDescription,
          eventDate: eventDate,
          payload: json.encode({
            'date': eventDate.toIso8601String(),
            'type': eventDescription,
            'category': category,
          }),
        );
      } else {
        // Schedule for the exact event time
        final eventHour = int.tryParse(eventData['event_hour'] ?? '9') ?? 9;
        final eventMinute = int.tryParse(eventData['event_minute'] ?? '0') ?? 0;
        final eventDateTime = DateTime(
          eventDate.year,
          eventDate.month,
          eventDate.day,
          eventHour,
          eventMinute,
        );

        await notificationService.scheduleEventNotification(
          notificationId: notificationId,
          title: category,
          body: eventDescription.isEmpty ? 'Event reminder' : eventDescription,
          eventDateTime: eventDateTime,
          payload: json.encode({
            'date': eventDate.toIso8601String(),
            'type': eventDescription,
            'category': category,
            'hour': eventHour.toString(),
            'minute': eventMinute.toString(),
          }),
        );
      }

      debugPrint('Notification scheduled for event: $eventDescription');
    } catch (e) {
      debugPrint('Error scheduling notification: $e');
    }
  }

  // Reschedule all notifications for existing events (on app start)
  Future<void> _rescheduleAllNotifications() async {
    try {
      final notificationService = NotificationService();
      
      if (!notificationService.notificationsEnabled) {
        return;
      }

      // Cancel all existing notifications first
      await notificationService.cancelAllNotifications();

      // Reschedule notifications for all events
      events.forEach((date, eventsList) {
        for (var eventData in eventsList) {
          _scheduleEventNotification(
            eventDate: date,
            eventData: eventData,
          );
        }
      });

      debugPrint('Rescheduled notifications for ${events.length} event dates');
    } catch (e) {
      debugPrint('Error rescheduling notifications: $e');
    }
  }

  // Build events list for current month
  Widget _buildEventsList() {
    final currentMonthEvents = events.entries
        .where((entry) => entry.key.month == _currentMonthIndex + 1 && 
                         entry.key.year == _currentYear)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: currentMonthEvents.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.event_busy,
                    size: 64,
                    color: Colors.grey[300],
                  ),
                  SizedBox(height: 16),
                  Text(
                    'No events for ${months[_currentMonthIndex]} $_currentYear',
                    style: TextStyle(
                      color: Colors.grey[600],
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 8),
                  ElevatedButton.icon(
                    onPressed: () {
                      final now = DateTime.now();
                      // Use today's date if it's in the current month, otherwise use the first day
                      if (now.year == _currentYear && now.month == _currentMonthIndex + 1) {
                        setState(() {
                          _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, now.day);
                        });
                      } else {
                        setState(() {
                          _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);
                        });
                      }
                      Future.delayed(Duration.zero, () {
                        _showEventDialog();
                      });
                    },
                    icon: Icon(Icons.add),
                    label: Text('Add Event'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 16.0),
              itemCount: currentMonthEvents.length,
              itemBuilder: (context, dateIndex) {
                final date = currentMonthEvents[dateIndex].key;
                final dayEvents = currentMonthEvents[dateIndex].value;
                final dayOfWeek = [
                  'Mon',
                  'Tue',
                  'Wed',
                  'Thu',
                  'Fri',
                  'Sat',
                  'Sun'
                ][date.weekday - 1];

                return Column(
                  children: [
                    if (dateIndex > 0)
                      Divider(
                          height: 32,
                          thickness: 1,
                          color: Colors.grey.shade200,
                          indent: 70,
                          endIndent: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Day indicator
                          SizedBox(
                            width: 50,
                            child: Column(
                              children: [
                                Text(
                                  dayOfWeek,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: Colors.grey[600],
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: date.day == DateTime.now().day &&
                                            date.month == DateTime.now().month &&
                                            date.year == DateTime.now().year
                                        ? Colors.black
                                        : Colors.grey.shade200,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: Text(
                                      '${date.day}',
                                      style: TextStyle(
                                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                                        color: date.day == DateTime.now().day &&
                                                date.month == DateTime.now().month &&
                                                date.year == DateTime.now().year
                                            ? Colors.white
                                            : Colors.black87,
                      ),
                    ),
                  ),
                ),
              ],
            ),
                          ),

                          // Event list for the day
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: dayEvents.asMap().entries.map((entry) {
                                final eventIndex = entry.key;
                                final event = entry.value;

                                String category = event['category'] ?? 'Personal';
                                if (category.isEmpty) {
                                  category = 'Personal';
                                }

                                if (event['title'] == null || event['title']!.isEmpty) {
                                  event['title'] = category;
                                }

                                final backgroundColor = Colors.white;
                                final isAllDay = event['is_all_day'] == 'true';
                                final eventHour = int.tryParse(event['event_hour'] ?? '9') ?? 9;
                                final eventMinute = int.tryParse(event['event_minute'] ?? '0') ?? 0;

                                final eventTime = DateTime(
                                  date.year,
                                  date.month,
                                  date.day,
                                  eventHour,
                                  eventMinute,
                                );

                                final now = DateTime.now();
                                final bool isExpired = isAllDay
                                    ? now.isAfter(DateTime(date.year, date.month, date.day, 23, 59))
                                    : now.isAfter(eventTime);

                                return GestureDetector(
                                  onTap: () {},
                                  child: Slidable(
                                    key: Key('${date.toString()}_$eventIndex'),
                                    endActionPane: ActionPane(
                                      motion: const ScrollMotion(),
                                      extentRatio: 0.25,
                                      children: [
                                        SlidableAction(
                                          onPressed: (context) async {
                                            final normalizedDate = normalizeDate(date);
                                            final eventToDelete = events[normalizedDate]![eventIndex];
                                            
                                            // Cancel notification for this event
                                            try {
                                              final notificationId = (normalizedDate.millisecondsSinceEpoch + (eventToDelete['type'] ?? '').hashCode) % 100000;
                                              final notificationService = NotificationService();
                                              await notificationService.cancelNotification(notificationId);
                                              debugPrint('Notification cancelled for deleted event');
                                            } catch (e) {
                                              debugPrint('Error cancelling notification: $e');
                                            }
                                            
                                            setState(() {
                                              events[normalizedDate]!.removeAt(eventIndex);
                                              if (events[normalizedDate]!.isEmpty) {
                                                events.remove(normalizedDate);
                                              }
                                            });
                                            
                                            // Delete from Supabase only if user is logged in (not guest)
                                            final firebaseUser = firebase_auth.FirebaseAuth.instance.currentUser;
                                            if (firebaseUser != null) {
                                              try {
                                                final category = eventToDelete['category'] ?? 'Personal';
                                                final taskType = CalendarService.categoryToTaskType[category] ?? 1;
                                                await _calendarService.deleteCalendarEvent(
                                                  firebaseUid: firebaseUser.uid,
                                                  taskDate: normalizedDate,
                                                  taskDescription: eventToDelete['type'] ?? eventToDelete['title'] ?? '',
                                                  taskType: taskType,
                                                );
                                                debugPrint('Event deleted from Supabase');
                                              } catch (e) {
                                                debugPrint('Error deleting from Supabase: $e');
                                              }
                                            } else {
                                              debugPrint('Guest user - event deleted from local storage only');
                                            }
                                            
                                            await _saveEvents();
                                          },
                                          backgroundColor: Colors.red,
                                          foregroundColor: Colors.white,
                                          icon: Icons.delete_outline,
                                          autoClose: true,
                                          padding: EdgeInsets.zero,
                                          borderRadius: BorderRadius.only(
                                            topLeft: Radius.circular(12),
                                            bottomLeft: Radius.circular(12),
                                          ),
                                        ),
                                      ],
                                    ),
                                    child: Container(
                                      margin: EdgeInsets.only(left: 8, top: 8, bottom: 8, right: 0),
                                      decoration: BoxDecoration(
                                        color: backgroundColor,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: Colors.black.withValues(alpha: 0.2),
                                          width: 1,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.05),
                                            blurRadius: 8,
                                            offset: Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Padding(
                                        padding: EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    event['title'] ?? '',
                                                    style: TextStyle(
                                                      color: Colors.black,
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 16,
                                                      decoration: isExpired
                                                          ? TextDecoration.lineThrough
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                                Container(
                                                  padding: EdgeInsets.symmetric(
                                                      horizontal: 10, vertical: 6),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black.withValues(alpha: 0.1),
                                                    borderRadius: BorderRadius.circular(12),
                                                  ),
                                                  child: Text(
                                                    _formatTime12Hour(event),
                                                    style: TextStyle(
                                                      color: Colors.black,
                                                      fontWeight: FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            SizedBox(height: 8),
                                            Text(
                                              event['type'] ?? '',
                                              style: TextStyle(
                                                color: Colors.black,
                                                fontSize: 14,
                                                decoration: isExpired
                                                    ? TextDecoration.lineThrough
                                                    : null,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  // Build full calendar view with events
  Widget _buildFullCalendarView() {
    final monthEvents = events.entries
        .where((entry) => entry.key.month == _currentMonthIndex + 1 && 
                         entry.key.year == _currentYear)
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Column(
            children: [
              // Header with month/year and close button
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 20, 20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    bottom: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${months[_currentMonthIndex]} $_currentYear',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                        letterSpacing: -0.5,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.black87, size: 24),
                      onPressed: () => setState(() => showFullCalendar = false),
                    ),
                  ],
                ),
              ),
              // Events list
              Expanded(
                child: monthEvents.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.event_busy,
                              size: 64,
                              color: Colors.grey[300],
                            ),
                            SizedBox(height: 16),
                            Text(
                              'No events for ${months[_currentMonthIndex]} $_currentYear',
                              style: TextStyle(color: Colors.grey[600]),
                            ),
                          ],
                        ),
                      )
                    : _buildEventsList(),
              ),
              // Next button at the bottom
              Container(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: Colors.grey[200]!),
                  ),
                ),
                child: ElevatedButton(
                  onPressed: () {
                    // Check if photo is added before allowing navigation
                    if (_uploadedImagePath == null || !File(_uploadedImagePath!).existsSync()) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          margin: EdgeInsets.only(bottom: 10, left: 10, right: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          backgroundColor: Colors.red.shade400,
                          content: Row(
                            children: [
                              Icon(Icons.error_outline, color: Colors.white),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Please add a photo before proceeding',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                          duration: Duration(seconds: 3),
                        ),
                      );
                      return;
                    }
                    Navigator.pushReplacement(
                      context,
                      PageRouteBuilder(
                        pageBuilder: (context, animation, secondaryAnimation) => const ConfigurationPage(),
                        transitionsBuilder: (context, animation, secondaryAnimation, child) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(0.3, 0),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              )),
                              child: child,
                            ),
                          );
                        },
                        transitionDuration: Duration(milliseconds: 400),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 40, vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    minimumSize: Size(double.infinity, 56),
                  ),
                  child: Text(
                    'Next',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Floating action button
          Positioned(
            bottom: 90,
            right: 16,
            child: FloatingActionButton(
              onPressed: () {
                final now = DateTime.now();
                // Use today's date if it's in the current month, otherwise use the first day
                if (now.year == _currentYear && now.month == _currentMonthIndex + 1) {
                  setState(() {
                    _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, now.day);
                  });
                } else {
                  setState(() {
                    _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);
                  });
                }
                Future.delayed(Duration.zero, () {
                  _showEventDialog();
                });
              },
              backgroundColor: Colors.black,
              elevation: 4,
              child: const Icon(Icons.add, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Center(
          child: CircularProgressIndicator(),
        ),
      );
    }

    return showFullCalendar
        ? _buildFullCalendarView()
        : Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          '${months[_currentMonthIndex]} $_currentYear',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: -0.5,
          ),
        ),
        iconTheme: IconThemeData(color: Colors.black),
      ),
      body: Container(
        decoration: BoxDecoration(
          color: Colors.white,
        ),
        child: Column(
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 8,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: Colors.grey[100],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: AnimatedBuilder(
                          animation: _progressAnimation,
                          builder: (context, child) {
                            return LinearProgressIndicator(
                              value: _progressAnimation.value,
                              backgroundColor: Colors.transparent,
                              valueColor: AlwaysStoppedAnimation<Color>(Colors.black),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 16),
                  AnimatedBuilder(
                    animation: _progressAnimation,
                    builder: (context, child) {
                      return Text(
                        '${(_progressAnimation.value * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                          letterSpacing: 0.5,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: Text(
                'Colorcode important dates & get reminders',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Colors.black,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: ClampingScrollPhysics(),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: double.infinity,
                        constraints: BoxConstraints(maxWidth: 280),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.black.withValues(alpha: 0.08),
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 20,
                              offset: Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.vertical(
                                    top: Radius.circular(16),
                                  ),
                                  child: SizedBox(
                                    height: 180,
                                    width: double.infinity,
                                    child: Stack(
                                      children: [
                                        _getImagePath(_currentMonthIndex) != null &&
                                                _uploadedImagePath != null &&
                                                File(_uploadedImagePath!).existsSync()
                                            ? ClipRRect(
                                                child: Stack(
                                                  fit: StackFit.expand,
                                                  clipBehavior: Clip.hardEdge,
                                                  children: [
                                                    // Background
                                                    Container(
                                                      color: Colors.grey[200],
                                                    ),
                                                    // Image with transformations - order: translate -> scale -> rotate
                                                    // Match the editor preview exactly
                                                    Center(
                                                      child: Transform.translate(
                                                        offset: _imageOffset,
                                                        child: Transform.scale(
                                                          scale: _imageScale,
                                                          child: Transform.rotate(
                                                            angle: _imageRotation * math.pi / 180,
                                                            child: _imageBytes != null
                                                                ? Image.memory(
                                                                    _imageBytes!,
                                                                    key: ValueKey('image_${_imageVersion}_$_imageTimestamp'),
                                                                    fit: BoxFit.contain,
                                                                    alignment: Alignment.center,
                                                                    width: 280,
                                                                    height: 180,
                                                                    errorBuilder: (context, error, stackTrace) {
                                                                      return Container(
                                                                        color: Colors.grey[200],
                                                                        child: Icon(
                                                                          Icons.image_not_supported,
                                                                          size: 40,
                                                                          color: Colors.grey[400],
                                                                        ),
                                                                      );
                                                                    },
                                                                  )
                                                                : Image.file(
                                                                    File(_uploadedImagePath!),
                                                                    key: ValueKey('image_${_imageVersion}_$_imageTimestamp'),
                                                                    fit: BoxFit.contain,
                                                                    alignment: Alignment.center,
                                                                    width: 280,
                                                                    height: 180,
                                                                    errorBuilder: (context, error, stackTrace) {
                                                                      return Container(
                                                                        color: Colors.grey[200],
                                                                        child: Icon(
                                                                          Icons.image_not_supported,
                                                                          size: 40,
                                                                          color: Colors.grey[400],
                                                                        ),
                                                                      );
                                                                    },
                                                                  ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : GestureDetector(
                                                onTap: _pickImage,
                                                child: Container(
                                                  color: Colors.grey[200],
                                                  child: Center(
                                                    child: Column(
                                                      mainAxisAlignment: MainAxisAlignment.center,
                                                      children: [
                                                        Icon(
                                                          Icons.camera_alt,
                                                          size: 50,
                                                          color: Colors.black87,
                                                        ),
                                                        SizedBox(height: 16),
                                                        Text(
                                                          'Click to add a pic',
                                                          style: TextStyle(
                                                            fontSize: 14,
                                                            color: Colors.blue,
                                                            decoration: TextDecoration.underline,
                                                            decorationColor: Colors.blue,
                                                          ),
                                                        ),
                                                        SizedBox(height: 4),
                                                        Text(
                                                          'from phone gallary',
                                                          style: TextStyle(
                                                            fontSize: 14,
                                                            color: Colors.blue,
                                                            decoration: TextDecoration.underline,
                                                            decorationColor: Colors.blue,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                        // Upload image button - Camera option
                                        Positioned(
                                          bottom: 8,
                                          right: 8,
                                          child: GestureDetector(
                                            onTap: _pickImage,
                                            child: Container(
                                              width: 36,
                                              height: 36,
                                              decoration: BoxDecoration(
                                                color: Colors.black,
                                                shape: BoxShape.circle,
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black.withValues(alpha: 0.3),
                                                    blurRadius: 6,
                                                    offset: const Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: const Icon(
                                                Icons.camera_alt,
                                                color: Colors.white,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: GestureDetector(
                                    onTap: () {
                                      final now = DateTime.now();
                                      // Use today's date if it's in the current month, otherwise use the first day
                                      if (now.year == _currentYear && now.month == _currentMonthIndex + 1) {
                                        setState(() {
                                          _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, now.day);
                                        });
                                      } else {
                                        setState(() {
                                          _selectedDate = DateTime(_currentYear, _currentMonthIndex + 1, 1);
                                        });
                                      }
                                      Future.delayed(Duration.zero, () {
                                        _showEventDialog();
                                      });
                                    },
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(alpha: 0.2),
                                            blurRadius: 4,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Icon(
                                        Icons.add,
                                        color: Colors.black87,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(height: 2),
                            Text(
                              '${months[_currentMonthIndex]} $_currentYear',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            SizedBox(height: 2),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                                    children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                                        .map((day) => Expanded(
                                              child: Center(
                                                child: Text(
                                                  day,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.black87,
                                                  ),
                                                ),
                                              ),
                                            ))
                                        .toList(),
                                  ),
                                  SizedBox(height: 4),
                                  SizedBox(
                                    height: 220,
                                    child: _buildCalendarGrid(),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(height: 8),
                          ],
                        ),
                      ),
                      SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GestureDetector(
                            onTap: _previousMonth,
                            child: Container(
                              padding: EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.05),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.black.withValues(alpha: 0.1),
                                  width: 1,
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_back,
                                color: Colors.black87,
                                size: 22,
                              ),
                            ),
                          ),
                          SizedBox(width: 24),
                          GestureDetector(
                            onTap: _nextMonth,
                            child: Container(
                              padding: EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.05),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.black.withValues(alpha: 0.1),
                                  width: 1,
                                ),
                              ),
                              child: Icon(
                                Icons.arrow_forward,
                                color: Colors.black87,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
            // Next button at the bottom
            Container(
              padding: EdgeInsets.fromLTRB(24, 20, 24, 24),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
                ),
              ),
              child: SafeArea(
                child: ElevatedButton(
                  onPressed: () {
                    // Check if photo is added before allowing navigation
                    if (_uploadedImagePath == null || !File(_uploadedImagePath!).existsSync()) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          margin: EdgeInsets.only(bottom: 10, left: 10, right: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          backgroundColor: Colors.red.shade400,
                          content: Row(
                            children: [
                              Icon(Icons.error_outline, color: Colors.white),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Please add a photo before proceeding',
                                  style: TextStyle(color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                          duration: Duration(seconds: 3),
                        ),
                      );
                      return;
                    }
                    // Navigate to configuration page
                    Navigator.pushReplacement(
                      context,
                      PageRouteBuilder(
                        pageBuilder: (context, animation, secondaryAnimation) => const ConfigurationPage(),
                        transitionsBuilder: (context, animation, secondaryAnimation, child) {
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(0.3, 0),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              )),
                              child: child,
                            ),
                          );
                        },
                        transitionDuration: Duration(milliseconds: 400),
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(horizontal: 40, vertical: 18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30),
                    ),
                    elevation: 0,
                    shadowColor: Colors.transparent,
                    minimumSize: Size(double.infinity, 56),
                  ),
                  child: Text(
                    'Next',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
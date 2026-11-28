import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../app/app_theme.dart';
import '../models/event.dart';
import '../providers/events_provider.dart';
import '../widgets/events/events_header.dart';
import '../widgets/events/events_category_selector.dart';
import '../widgets/events/calendar_view.dart';
import '../widgets/events/event_list_item.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, this.requestedDate});

  final DateTime? requestedDate;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  DateTime _currentDate = DateTime.now();
  DateTime _selectedDate = DateTime.now();
  String _selectedCategory = 'All';

  static const List<String> _monthNames = [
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
    'December',
  ];

  static const _categories = [
    (label: 'All', dotColor: null),
    (label: 'Corporate', dotColor: Color(0xFF3B82F6)),
    (label: 'Community', dotColor: Color(0xFF22C55E)),
  ];

  @override
  void initState() {
    super.initState();
    final events = context.read<EventsProvider>();
    _setSelectedDate(
      widget.requestedDate ?? events.lastSelectedDate ?? _selectedDate,
    );
    _loadSelectedMonth(forceRefresh: true);
  }

  @override
  void didUpdateWidget(EventsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final date = widget.requestedDate;
    if (date != null && date != oldWidget.requestedDate) {
      _setSelectedDate(date);
      _loadSelectedMonth();
    }
  }

  void _setSelectedDate(DateTime date) {
    _selectedDate = date;
    _currentDate = DateTime(date.year, date.month);
    context.read<EventsProvider>().setLastSelectedDate(date);
  }

  void _loadSelectedMonth({bool forceRefresh = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _fetchEvents(forceRefresh: forceRefresh);
    });
  }

  Future<void> _fetchEvents({bool forceRefresh = false}) async {
    final eventsProvider = Provider.of<EventsProvider>(context, listen: false);
    await eventsProvider.fetchEventsForMonth(
      date: _currentDate,
      forceRefresh: forceRefresh,
    );
  }

  List<Event> _getEventsForDate(DateTime date, List<Event> events) {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    return events.where((event) {
      final matchesDate = event.date == dateStr;
      final matchesCategory =
          _selectedCategory == 'All' ||
          event.type.name == _selectedCategory.toLowerCase();
      return matchesDate && matchesCategory;
    }).toList();
  }

  List<String> _getEventColorsForDate(DateTime date, List<Event> events) {
    final dateEvents = _getEventsForDate(date, events);
    if (dateEvents.isEmpty) return [];
    // Dot color follows the event type, like the badges (blue Corporate, green Community)
    return dateEvents
        .map((e) => e.type == EventType.corporate ? '#3B82F6' : '#22C55E')
        .toList();
  }

  void _changeMonth(int increment) {
    setState(() {
      _setSelectedDate(
        DateTime(_currentDate.year, _currentDate.month + increment),
      );
    });
    _fetchEvents();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    // Adaptive scaling factor based on screen height
    final isSmallScreen = screenHeight < 800;

    // Adaptive spacing
    final horizontalPadding = isSmallScreen
        ? 16.0
        : math.max(20.0, math.min(24.0, screenWidth * 0.06));
    final sectionSpacing = isSmallScreen
        ? 20.0
        : math.max(24.0, math.min(32.0, screenHeight * 0.04));

    final selectedDateFontSize = isSmallScreen ? 18.0 : 20.0;
    final eventCountFontSize = isSmallScreen ? 12.0 : 14.0;

    return Consumer<EventsProvider>(
      builder: (context, eventsProvider, _) {
        final month = eventsProvider.eventsForMonth(_currentDate);
        final events = month.events;
        final filteredEventsList = _getEventsForDate(_selectedDate, events);

        return Scaffold(
          backgroundColor: isDark ? Colors.black : const Color(0xFFF9FAFB),
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: () => _fetchEvents(forceRefresh: true),
              color: AppTheme.accent,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EventsHeader(),
                    EventsCategorySelector(
                      selectedCategory: _selectedCategory,
                      onCategorySelected: (category) {
                        setState(() => _selectedCategory = category);
                      },
                      categories: _categories,
                    ),
                    SizedBox(height: sectionSpacing),
                    CalendarView(
                      currentDate: _currentDate,
                      selectedDate: _selectedDate,
                      onDateSelected: (date) {
                        final previousMonth = _currentDate;
                        setState(() => _setSelectedDate(date));
                        if (_currentDate != previousMonth) _fetchEvents();
                      },
                      onMonthChanged: _changeMonth,
                      events: events,
                      getEventColorsForDate: _getEventColorsForDate,
                    ),
                    SizedBox(height: sectionSpacing),
                    // Selected Date Header
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Flexible(
                            child: Text(
                              '${_monthNames[_selectedDate.month - 1]} ${_selectedDate.day}',
                              style: TextStyle(
                                fontSize: selectedDateFontSize,
                                fontWeight: FontWeight.w500,
                                color: isDark ? Colors.white : Colors.black,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${filteredEventsList.length} Event${filteredEventsList.length != 1 ? 's' : ''}',
                            style: TextStyle(
                              fontSize: eventCountFontSize,
                              fontWeight: FontWeight.w500,
                              color: Colors.grey.shade500,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    // Events List
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        children: [
                          ...filteredEventsList.map(
                            (event) => EventListItem(
                              event: event,
                              selectedDate: _selectedDate,
                            ),
                          ),
                          if (month.error case final error?)
                            Column(
                              children: [
                                Text(error),
                                TextButton(
                                  onPressed: () =>
                                      _fetchEvents(forceRefresh: true),
                                  child: const Text('Retry'),
                                ),
                              ],
                            )
                          else if (month.isLoading)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: CircularProgressIndicator(
                                color: AppTheme.accent,
                              ),
                            )
                          else if (filteredEventsList.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 40),
                              child: SizedBox(
                                width: double.infinity,
                                child: Column(
                                  children: [
                                    Icon(
                                      Icons.event_busy,
                                      size: 48,
                                      color: isDark
                                          ? Colors.white.withOpacity(0.5)
                                          : Colors.black.withOpacity(0.5),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No events scheduled',
                                      style: TextStyle(
                                        color: Colors.grey.shade500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

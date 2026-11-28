import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../app/app_theme.dart';
import '../models/venue.dart';
import '../providers/location_provider.dart';
import '../services/api_service.dart';
import '../widgets/venue_detail/venue_hero_image.dart';
import '../widgets/venue_detail/venue_header_buttons.dart';
import '../widgets/venue_detail/venue_title_section.dart';
import '../widgets/venue_detail/venue_exclusive_offer.dart';
import '../widgets/venue_detail/venue_contact_info.dart';
import '../widgets/venue_detail/venue_about_comments_section.dart';
import '../widgets/venue_detail/venue_action_buttons.dart';

class VenueDetailScreen extends StatefulWidget {
  final String venueId;

  const VenueDetailScreen({super.key, required this.venueId});

  @override
  State<VenueDetailScreen> createState() => _VenueDetailScreenState();
}

class _VenueDetailScreenState extends State<VenueDetailScreen> {
  ApiService get _apiService => context.read<ApiService>();
  Venue? _venue;
  bool _isLoading = true;
  int _request = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchVenue();
  }

  @override
  void didUpdateWidget(VenueDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.venueId != oldWidget.venueId) _fetchVenue();
  }

  Future<void> _fetchVenue() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final id = widget.venueId;
    final request = ++_request;
    try {
      final locationProvider = Provider.of<LocationProvider>(
        context,
        listen: false,
      );
      final venue = await _apiService.getVenue(
        id,
        lat: locationProvider.latitude,
        lng: locationProvider.longitude,
      );

      if (!mounted || request != _request) return;
      setState(() {
        _venue = venue;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: isDark ? Colors.black : const Color(0xFFF9FAFB),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(color: AppTheme.accent),
              const SizedBox(height: 16),
              Text(
                'Loading venue...',
                style: TextStyle(color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      );
    }

    if (_error != null || _venue == null) {
      return Scaffold(
        backgroundColor: isDark ? Colors.black : const Color(0xFFF9FAFB),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, size: 48, color: Colors.red),
                const SizedBox(height: 16),
                Text(
                  _error ?? 'Venue not found',
                  style: const TextStyle(color: Colors.red),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    if (context.canPop()) {
                      context.pop();
                    } else {
                      context.go('/discover');
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Go Back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final venue = _venue!;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : const Color(0xFFF9FAFB),
      body: Stack(
        children: [
          SingleChildScrollView(
            child: Column(
              children: [
                VenueHeroImage(imageUrl: venue.image, isDark: isDark),
                Transform.translate(
                  offset: const Offset(0, -64),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        VenueTitleSection(venue: venue, isDark: isDark),
                        const SizedBox(height: 32),
                        VenueExclusiveOffer(venue: venue, isDark: isDark),
                        const SizedBox(height: 24),
                        VenueContactInfo(venue: venue, isDark: isDark),
                        const SizedBox(height: 24),
                        VenueAboutCommentsSection(venue: venue, isDark: isDark),
                        const SizedBox(height: 24),
                        VenueActionButtons(venueId: venue.id),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          VenueHeaderButtons(venue: venue),
        ],
      ),
    );
  }
}

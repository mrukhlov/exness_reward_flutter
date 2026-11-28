import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../app/app_theme.dart';
import '../providers/location_provider.dart';
import '../providers/favorites_provider.dart';
import '../utils/geo_utils.dart';
import '../widgets/favorite_action.dart';
import '../widgets/saved_places/saved_places_header.dart';
import '../widgets/saved_places/saved_places_empty_state.dart';
import '../widgets/saved_places/saved_places_list_item.dart';

class SavedPlacesScreen extends StatefulWidget {
  const SavedPlacesScreen({super.key});

  @override
  State<SavedPlacesScreen> createState() => _SavedPlacesScreenState();
}

class _SavedPlacesScreenState extends State<SavedPlacesScreen> {
  @override
  void initState() {
    super.initState();
    final favorites = context.read<FavoritesProvider>();
    if (favorites.isLoading) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) favorites.loadFavorites();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final locationProvider = Provider.of<LocationProvider>(context);
    final favoritesProvider = context.watch<FavoritesProvider>();
    final savedVenues = favoritesProvider.venues;

    return Scaffold(
      backgroundColor: isDark ? Colors.black : const Color(0xFFF9FAFB),
      body: SafeArea(
        child: Column(
          children: [
            const SavedPlacesHeader(),
            Expanded(
              child: favoritesProvider.isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppTheme.accent),
                    )
                  : favoritesProvider.error != null
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.red,
                          ),
                          const SizedBox(height: 16),
                          Text(favoritesProvider.error!),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: favoritesProvider.loadFavorites,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  : savedVenues.isEmpty
                  ? const SavedPlacesEmptyState()
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: savedVenues.length,
                      itemBuilder: (context, index) {
                        final venue = savedVenues[index];
                        final distance =
                            locationProvider.latitude != null &&
                                locationProvider.longitude != null
                            ? calculateDistance(
                                locationProvider.latitude!,
                                locationProvider.longitude!,
                                venue.lat,
                                venue.lng,
                              )
                            : venue.distance;

                        return SavedPlacesListItem(
                          venue: venue,
                          distance: distance,
                          onToggleFavorite:
                              favoritesProvider.isUpdating(venue.id)
                              ? null
                              : () => toggleVenueFavorite(context, venue),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/venue.dart';
import '../providers/favorites_provider.dart';

Future<void> toggleVenueFavorite(BuildContext context, Venue venue) async {
  try {
    await context.read<FavoritesProvider>().toggleFavorite(venue);
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Could not update saved places. Try again.'),
      ),
    );
  }
}

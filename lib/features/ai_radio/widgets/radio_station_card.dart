import 'package:flutter/material.dart';

import '../models/radio_station_model.dart';

/// Card widget displaying an AI radio station.
class RadioStationCard extends StatelessWidget {
  const RadioStationCard({super.key, required this.station, this.onTap});

  final RadioStationModel station;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.radio),
        title: Text(station.name),
        subtitle: Text(station.category),
      ),
    );
  }
}

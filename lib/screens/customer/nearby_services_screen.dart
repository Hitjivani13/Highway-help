import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:highway_help/models/highway_service.dart';

class NearbyServicesScreen extends StatefulWidget {
  const NearbyServicesScreen({super.key});

  @override
  State<NearbyServicesScreen> createState() => _NearbyServicesScreenState();
}

class _NearbyServicesScreenState extends State<NearbyServicesScreen> {
  HighwayServiceType? _filter;

  static const services = <HighwayService>[
    HighwayService(
      name: 'Sanand Highway Fuel',
      type: HighwayServiceType.petrol,
      location: 'NH47, Sanand',
      distanceKm: 4.2,
      openStatus: 'Open 24 hours',
    ),
    HighwayService(
      name: 'Bavla EV Charging',
      type: HighwayServiceType.charging,
      location: 'Rajkot–Ahmedabad highway',
      distanceKm: 7.8,
      openStatus: 'Demo availability',
    ),
    HighwayService(
      name: 'Ahmedabad Toll Plaza Fuel',
      type: HighwayServiceType.petrol,
      location: 'Ahmedabad approach',
      distanceKm: 12.5,
      openStatus: 'Open now',
    ),
  ];

  Future<void> _openMap(String location) async {
    final uri = Uri.parse(
      'https://www.openstreetmap.org/search?query=${Uri.encodeComponent(location)}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Could not open map')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleServices = _filter == null
        ? services
        : services.where((service) => service.type == _filter).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Nearby services')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Demo places'),
              subtitle: Text(
                'Live availability will be added with a map service later.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: const Text('All'),
                selected: _filter == null,
                onSelected: (_) => setState(() => _filter = null),
              ),
              FilterChip(
                label: const Text('Petrol pumps'),
                selected: _filter == HighwayServiceType.petrol,
                onSelected: (_) =>
                    setState(() => _filter = HighwayServiceType.petrol),
              ),
              FilterChip(
                label: const Text('Charging stations'),
                selected: _filter == HighwayServiceType.charging,
                onSelected: (_) =>
                    setState(() => _filter = HighwayServiceType.charging),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...visibleServices.map(
            (service) => Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: ListTile(
                leading: CircleAvatar(
                  child: Icon(
                    service.type == HighwayServiceType.petrol
                        ? Icons.local_gas_station
                        : Icons.ev_station,
                  ),
                ),
                title: Text(service.name),
                subtitle: Text(
                  '${service.location}\n'
                  '${service.distanceKm.toStringAsFixed(1)} km • '
                  '${service.openStatus}',
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: const Icon(Icons.directions),
                  onPressed: () => _openMap(service.location),
                  tooltip: 'Open map',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

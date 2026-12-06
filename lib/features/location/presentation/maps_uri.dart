/// Opens in Google Maps (the app if installed, else the browser) with a pin
/// at the coordinates. Only the coordinates go in the link, no name.
Uri mapsSearchUri({required double lat, required double lng}) => Uri.https(
      'www.google.com',
      '/maps/search/',
      <String, String>{
        'api': '1',
        'query': '${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}',
      },
    );

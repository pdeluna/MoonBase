import 'package:flutter_test/flutter_test.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_flight.dart';
import 'package:moonbase_skeleton/features/location/presentation/globe/globe_pin_style.dart';

void main() {
  test('pins are small over the whole Earth and grow when zoomed in', () {
    expect(pinSizeAt(-0.5, isMe: false), kPinMinSize);
    expect(pinSizeAt(0, isMe: false), kPinMinSize);
    expect(
      pinSizeAt(kGlobeFocusZoom, isMe: false),
      greaterThan(pinSizeAt(1, isMe: false)),
    );
    expect(pinSizeAt(kGlobeMaxZoom, isMe: false), lessThanOrEqualTo(kPinMaxSize));
  });

  test('your pin is always a little larger', () {
    expect(
      pinSizeAt(2, isMe: true),
      pinSizeAt(2, isMe: false) + kMyPinExtra,
    );
  });

  test('labels show from region scale, or for the focused pin', () {
    expect(labelVisibleAt(0, isFocused: false), isFalse);
    expect(labelVisibleAt(0, isFocused: true), isTrue);
    expect(labelVisibleAt(kLabelsFromZoom, isFocused: false), isTrue);
    expect(labelVisibleAt(kGlobeFocusZoom, isFocused: false), isTrue);
  });

  test('restyle steps are a quarter zoom level apart', () {
    expect(zoomStyleStep(1.0), zoomStyleStep(1.1));
    expect(zoomStyleStep(1.0), isNot(zoomStyleStep(1.25)));
  });
}

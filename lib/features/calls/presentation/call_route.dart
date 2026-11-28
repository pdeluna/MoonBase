/// GoRoute path for the call screen.
const String callRoutePath = '/call/:baseId';

/// Location pushed for one base. Built from [callRoutePath] so the route
/// pattern and the push target cannot drift apart.
String callLocation(String baseId) =>
    callRoutePath.replaceFirst(':baseId', baseId);

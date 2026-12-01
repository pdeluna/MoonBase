// A Firestore path segment. Empty, ":", and "/" would split or escape the path.
export function isSegment(value: unknown): value is string {
  return (
    typeof value === "string" &&
    value.length > 0 &&
    !value.includes(":") &&
    !value.includes("/")
  );
}

import { storagePrefixForDeletedBase } from "../../src/bases/cleanupDeletedBase";

describe("storagePrefixForDeletedBase", () => {
  test("ends with a slash so abc does not match abcd", () => {
    const prefix = storagePrefixForDeletedBase("abc");
    expect(prefix).toBe("bases/abc/");
    expect("bases/abc/media/photo.jpg".startsWith(prefix)).toBe(true);
    expect("bases/abcd/media/photo.jpg".startsWith(prefix)).toBe(false);
    expect("bases/abc".startsWith(prefix)).toBe(false);
  });

  test("rejects an empty id or an id that contains a slash", () => {
    expect(() => storagePrefixForDeletedBase("")).toThrow();
    expect(() => storagePrefixForDeletedBase("abc/def")).toThrow();
  });
});

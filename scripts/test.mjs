// 解析函数测试（仅使用测试用的虚构字符串，不会写入网站数据）
import assert from "node:assert/strict";
import { extractAppId, extractCodes, extractOrigPrice, parsePost } from "./collect.mjs";

assert.equal(extractAppId("https://apps.apple.com/us/app/foo/id1234567890?mt=8"), "1234567890");
assert.equal(extractAppId("https://itunes.apple.com/app/id987654321"), "987654321");
assert.equal(extractAppId("no link"), null);
assert.deepEqual(extractCodes("Promo code: TESTCODE12AB"), ["TESTCODE12AB"]);
assert.deepEqual(extractCodes("code: abcdefgh"), []);
assert.equal(extractOrigPrice("[iOS] Foo ($4.99 → Free)"), "$4.99");

const base = { selftext: "https://apps.apple.com/us/app/foo/id1234567890", permalink: "/r/x/1/", created_utc: 1700000000 };
assert.ok(parsePost({ ...base, title: "[iOS] Foo ($4.99 → Free)" }));
assert.equal(parsePost({ ...base, title: "[iOS] Foo ($4.99 → Free)", link_flair_text: "Expired" }), null);
assert.equal(parsePost({ ...base, title: "[iOS] Foo - 30 day free trial" }), null);
assert.equal(parsePost({ ...base, title: "[Android] Foo free" }), null);
assert.equal(parsePost({ ...base, title: "[iOS] Foo Lifetime IAP free" }).lifetime, true);
console.log("全部通过");

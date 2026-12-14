| measured region | sig B | calldata B | zero B | tokens | exec gas | tx standard | tx floor | billed | 6xtokens vs exec |
|---|---:|---:|---:|---:|---:|---:|---:|---|---|
| SLH-DSA-SHA2-128s optimized verify ACVP tcId 258 (msg 762B, ctx 216B) | 7,856 | 9,092 | 258 | 35,594 | 597,662 | 761,038 | 376,940 | standard 761,038 | exec dominates (+384,098) |
| SLH-DSA-SHA2-128s optimized verify ACVP tcId 263 (msg 7472B, ctx 208B) | 7,856 | 15,812 | 303 | 62,339 | 612,973 | 883,329 | 644,390 | standard 883,329 | exec dominates (+238,939) |
| SLH-DSA-SHA2-128s optimized verifyInternal ACVP tcId 427 (msg 253B) | 7,856 | 8,292 | 166 | 32,670 | 608,287 | 759,967 | 347,700 | standard 759,967 | exec dominates (+412,267) |
| SLH-DSA-SHA2-128s optimized verifyInternal ACVP tcId 428 (msg 1576B) | 7,856 | 9,636 | 189 | 37,977 | 601,555 | 774,463 | 400,770 | standard 774,463 | exec dominates (+373,693) |
| SLH-DSA-SHA2-128s optimized verifyDigest32 | 7,856 | 8,100 | 187 | 31,839 | 643,284 | 791,640 | 339,390 | standard 791,640 | exec dominates (+452,250) |
| SLH-DSA-SHA2-128s reference verify ACVP tcId 258 (msg 762B, ctx 216B) | 7,856 | 9,092 | 258 | 35,594 | 4,009,090 | 4,172,466 | 376,940 | standard 4,172,466 | exec dominates (+3,795,526) |
| SLH-DSA-SHA2-128s reference verifyDigest32 | 7,856 | 8,100 | 187 | 31,839 | 4,273,260 | 4,421,616 | 339,390 | standard 4,421,616 | exec dominates (+4,082,226) |

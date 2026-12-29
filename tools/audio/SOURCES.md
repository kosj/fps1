# 소리의 원본

## VARCO Sound (NCSOFT)

`make_world.py`, `make_gear.py`, `make_voice.py`, `make_people.py`가 쓰는 원본이다. 파일 이름은 `<이름>_<번호>__<ID 앞 8자리>`이고, 번호는 아래
ID의 차례다. ID로 VARCO Sound에서 같은 파일을 다시 받을 수 있다. 효과음은 text-to-sound, 음악은 music generate로 만들었다.

| 원본 이름 | 만든 파일 | 넣은 글 | 파일 ID |
|---|---|---|---|
| steel_steps | step_metal | single military boot footsteps on a thin steel catwalk grating, hollow metallic clank, dry close-mic, evenly spaced steps with silence between, no voice, no music | 65b0c298-fb3c-4e41-8541-c057b5164d5a<br>03a25a78-5982-4f1a-a40d-bc2380863244<br>0e0804cc-5405-4643-86e8-6ba61e6c6ad1<br>187998b0-9929-4382-bb37-2f34c36164f2<br>b1d05cea-749f-46d6-87c3-34f93e8b880b |
| concrete_steps | step, step_dull | single military boot footsteps on a hard concrete floor, solid low heel thud with a little grit under the sole, dry close-mic, evenly spaced steps with silence between, no voice, no music | 576c8696-57e4-49e0-b171-abfe4f6ee842<br>aed19a99-ee53-498b-8929-c92e54ebb06b<br>d592c068-2e94-41ce-924a-4325cf8678bf<br>80555480-b0fc-4b1f-bb58-612c15ef36d2<br>06425443-f4c8-4b2d-bc59-691c35bb581c |
| boot_steps | step_dirt | single military boot footsteps on loose gravel and dirt, crunchy, dry close-mic, evenly spaced steps with silence between, no voice, no music | 455f35ab-cfd5-4274-ad19-3c86993d7ef1<br>fd094336-4a3f-4e1d-976d-f185b2631ba2<br>30ca4900-4306-4135-9df0-48a0609b4c39<br>272529cc-b21a-4f12-8b4d-7c732f3effe7<br>051d1e8c-2070-4ce0-889d-c3508d3035d3 |
| snow_steps | step_snow | single heavy boot footsteps in packed snow, squeaky compressed crunch, dry close-mic, evenly spaced steps with silence between, no wind, no voice, no music | c9a06bb9-1dd4-4f4a-a67c-c73cf114f7a5<br>0053e6e9-5ac8-4f62-b931-5fdbec248d75<br>dd808861-eb3a-4050-88cb-d54a9c1e25e1<br>acc645c1-4e91-4d94-b81b-621f7be31943<br>25230551-a51e-47d8-ad9d-11f7412f30f1 |
| boot_thud | step_wood | single heavy boot footsteps on old wooden planks, hollow woody thud, dry close-mic, evenly spaced steps with silence between, no creaking door, no voice, no music | f514ec9b-a23a-4103-bcd4-3f9b6a0e1a01<br>d1270974-faf6-48a1-9f62-7a0e9094265f<br>a68eec80-4112-4b57-b6bf-b31c1f9e2aad<br>fd2c58ae-7560-4c3a-9b67-b7936e86175d<br>6775e148-79c4-44c7-9322-38d997249bdd |
| metal_ping | impact_metal | single rifle bullet impact on thick sheet metal, sharp metallic ping with short ricochet, dry close-mic, separate hits with silence between, no gunshot | 10138ba9-93b3-4bf8-92b5-74afb9f04c34<br>736731ab-e7fd-4f3c-aabc-e1f747099f66<br>6961d3b1-dd24-4226-b1d4-8cd8329477fe<br>8f4a152a-696c-45a3-91f4-cc4d9f18d2b5<br>da1fec37-464f-483d-8adf-e1ce84f6ee43 |
| dirt_thud | impact_dirt, impact_snow, flesh, hurt_2, hurt_3 | single bullet impact into dry dirt, dull thud with spray of soil and small stones, dry close-mic, separate hits with silence between, no gunshot | c547ebef-2d60-41f5-a448-49aa89d7096b<br>9b314fe4-4a3b-42cc-8df5-8260e94b19cd<br>2a261ba9-69ef-43af-9724-cbe8048bbc29<br>48ab22eb-a732-4d74-8e11-44dd499ab241<br>73758216-46cc-4c90-9713-c349eb8d251c |
| wood_bullet | impact_wood | single bullet impact into a wooden plank, sharp crack with splinters, dry close-mic, separate hits with silence between, no gunshot | fd132d86-0ed2-48fb-9d30-14e55f173952<br>4d0a1755-808b-4244-af15-31cdd8ec0c33<br>a8d57b3f-deaa-4161-b0b6-c07a6781e667<br>9aa07141-6be1-4e12-9c9a-31bde6aade19<br>f278a0fb-a589-446d-803d-214c98efe4cf |
| bullet_whizz | near_miss | supersonic bullet passing very close to the ear, sharp dry crack followed by a short whizz, separate passes with silence between, no gunshot | ea6bd468-7a4b-4d5f-8f99-42c1f7cd333f<br>5888d0cb-2c4f-4539-87fa-02e83a2341f1<br>f83a7d11-83a5-4d63-a6f5-e9620fda6d8c<br>cd6712ae-f253-4a61-ba4d-0ac7300a126c<br>145599ee-12cb-4301-9903-746552e84d5a |
| gear_fall | fall, death, hurt_2, hurt_3 | body in heavy military gear collapsing onto concrete, dull heavy thud with cloth and equipment rattle, dry close-mic, one fall, no voice | f7c42b5e-da07-4d70-8ee5-fad994fd0772<br>e68381d9-87e9-4d24-b84a-c2bdbc33c2da<br>c890f6f2-e2d9-4846-a87e-a36aab276258<br>b321601a-29d8-4e4a-a867-cdbcd89118fe<br>0946dddb-5c9e-40b9-9f2f-9520f0013b0a |
| war_horn | wave_horn | distant war horn siren blast announcing an incoming attack, one long low ominous tone, outdoors, no voice, no music | b808a005-5990-462f-b615-205bbbdc7dbf<br>11d4a080-dad6-4626-8366-5a8d3ef20dc4<br>3c6d7054-f255-463c-b04e-6a3941d36885<br>caa3b49c-a57f-4ac5-a225-4926370a715b<br>0b2b0efd-d05f-40ff-8a29-ad0b98feb272 |
| harbor_ambience | ambience_harbor | quiet harbor ambience, small waves lapping against a concrete quay, light sea breeze, very distant port hum, steady background, no birds, no horn, no voice, no music | c264e0f7-255c-430e-8a5f-fa93679140fc<br>eaa0d0a6-f004-4f67-a921-a2ee893dbaa6<br>54be857d-ff8d-4688-bbde-d1c291739a7e<br>e859c1b9-9cb2-4798-8efa-31ae77f2c150<br>6db69d4b-c5a1-4a50-a964-6f6f7603d2bf |
| refinery_ambience | ambience_refinery | oil refinery outdoor ambience, steady low machinery hum, distant furnace roar and faint pipe hiss, constant background, no alarms, no voice, no music | fe127a88-df66-4d0a-9067-d4eee79a1350<br>8ddc304e-52bf-4b0c-881a-d480e3599a57<br>e6ccd665-32a9-4893-8511-d7029bdceeb3<br>0f8a4968-dbc0-43c4-8e91-4038bd6eb070<br>fd176429-cabf-4a30-80f7-7f1853797c12 |
| mountain_wind | ambience_wind | cold mountain wind over a snowy outpost, steady airy gusts, no whistling melody, constant background, no voice, no music | 3a76335a-149e-48f3-bc5b-1207441f39a3<br>ab19e00e-6d10-4583-a109-ae7704302c8a<br>497d71aa-769e-4e8c-b5d8-1cfa4cac275a<br>15729f03-8454-4e23-a9fd-7cea093afa80<br>b02bd52a-c269-4207-87ab-0734681a6e63 |
| container_yard | ambience_yard | freight container yard ambience at day, light wind between steel containers, distant highway and faint diesel engines, steady background, no horn, no voice, no music | fa500360-6f8d-4332-90f0-c2382232c36c<br>ffed80ca-186e-4bdb-8732-de51a8e70137<br>5608d629-9469-457f-b803-e0a572c64cca<br>f8372dd0-8ef4-482b-aea8-d23ece6a8a82<br>757d9300-c1a4-420c-987c-7397afec8637 |
| desert_ambience | ambience_desert | dry desert compound ambience, warm light wind over dust and dry grass, faint insects far away, very quiet steady background, no birds, no voice, no music | 8eecf650-6b07-46b6-baa0-f265fc1df290<br>846e63ae-e0fd-4869-ad05-f43a56251e0e<br>edac11b8-aa3b-48c3-bc81-0abeef4b15de<br>f2373dcf-0d28-4c39-b156-0de48cef4322<br>ab722229-fefd-4e04-b38e-20ffdd68d167 |
| seagull_calls | amb_gull | a few distant seagull calls over open water, outdoors, natural echo, silence between calls, no waves, no voice, no music | 5c13b7b0-6ffc-4274-a204-2d53687972af<br>ecad9a5e-ca3f-4a6c-8f5b-68485c90a682<br>ad34c3aa-d2fb-49b4-9616-65364f420818<br>22167175-fbda-4c77-b180-a62ae5f06ec8 |
| steel_creak | amb_creak | slow creak and groan of a large steel container shifting, low metallic stress sound, outdoors, single event, no voice, no music | aa55cdea-0308-44bd-875f-13c2b94a051d<br>0464dc81-b04e-455c-bea0-019d667019c9<br>9d03cb5b-4165-46af-91f3-414a8a1d80af<br>6d0e2ed4-4ea1-4f01-a1f0-3178da1d5644 |
| steam_hiss | amb_steam, smoke_hiss | industrial steam valve releasing pressure, soft hiss that swells and fades, close, single event, no alarm, no voice, no music | 379f0b86-8c2b-4cd4-8635-12692e5132b3<br>8d78b970-dbed-4a37-ae0e-da5db15497c9<br>39c9119f-3f03-4d85-8dda-b16eaf240beb<br>5b3cf7e4-b9cc-48db-af02-093e1ee6e2c4 |
| smoke_grenade | smoke_pop | smoke grenade fuse pops with a dull thump, then thick smoke rushes out with a strong steady hiss, close, outdoors, no voice, no music, no explosion | d7ebbccc-5428-429e-befb-452b414c2e8b<br>b7ba00c4-c326-45cc-8cd2-8b61aad97ea8<br>95cdda81-9b16-4dea-8fe0-17a1920d3fd9<br>ebd04c97-3b15-459b-99d8-656bc602c988<br>92741a43-d6a6-4d4c-bec6-419173a58141 |
| pump_hum | amb_pump | steady electric pump motor running, constant low hum with light mechanical rattle, close, continuous, no start or stop, no voice, no music | 1068f8af-bb56-4ef7-9dd7-07ec4d8f26da<br>2a3908d3-63bc-4627-9688-77a4f6328c54<br>22fa0ef5-6d57-4738-a788-07e0ab233f56<br>8a078ee2-112e-490e-979c-e7dcf448f681 |
| cable_tap | amb_cable | steel cable tapping against a metal flagpole in the wind, irregular light clinks and cloth flapping, close, no voice, no music | 7308ff79-42fb-4bd6-b20b-bca6b04339f4<br>f5452243-e9d6-457d-b4ea-d52ad1240bee<br>6c9cca0f-0bbc-48a9-8ada-b698d60bdfe5<br>df4c3bfd-6d6c-4ca6-afd6-d1ceea677f50 |
| crow_caw | amb_crow | a single crow cawing two or three times in the distance, open cold air, silence around, no voice, no music | e3bb1664-a093-4d06-8034-b9383327c5d2<br>d1f208e4-359c-40dc-abc0-66dfcc352a0c<br>3ecfdb81-f16c-4636-afb2-8cfba4414c32<br>a43251d3-d630-414f-9690-9d172011609f |
| belt_rattle | rl_lmg_belt | linked ammunition belt being laid into a metal feed tray, chain links rattling and clicking, dry close-mic, separate takes with silence between, no voice, no music, no gunshot | 5e0099a2-2abc-4597-82c6-32a2cd695ea8<br>a33f147b-7112-4a70-8709-f8cbd342cb31<br>24450a15-45b6-493a-9a20-3f73b9c4fa9d<br>377fe0ce-2c3f-41ba-8155-5e543da36cd0<br>6c9f0eaf-1c38-471d-8692-a6e62c761cf5 |
| knife_draw | equip_knife | combat knife drawn quickly from a sheath, short metallic scrape with a soft cloth movement, dry close-mic, separate takes with silence between, no voice, no music | 373d0215-416b-4910-8daf-3c8bc3316ce3<br>1bd99b6d-bfcd-4944-81be-241b37c211bd<br>23484212-2689-4e14-a14c-109fbfcf3c2e<br>bfdec3f5-5ab3-4486-afd5-a60b21153427<br>9948d3f3-a0ae-4f01-b963-d1ce5181dfe5 |
| vest_pull | pouch, aim_in, aim_out, slide_2, equip_light, equip_heavy(일부) | hand pulling an object out of a nylon tactical vest pouch, short cloth rustle with a soft strap snap, dry close-mic, separate takes with silence between, no voice, no music | a36323f5-9767-4a75-be4e-ef825a675b05<br>60a5d789-954c-462b-bc7d-642871231e23<br>90c39d63-cafa-4819-b418-f19d78689a2c<br>b2163a6b-765d-492b-95d0-fcdce9e258a6<br>f4a04bcb-a76b-4acf-a70c-cf537dec7d4d |
| casing_hard | casing_hard_1~3, casing_wood_1~2(원본 2, 3, 5번) | empty brass rifle cartridge casing dropping on a hard concrete floor and bouncing, light bright metallic tinkle, dry close-mic, separate drops with silence between, no gunshot, no voice, no music | aee1e38b-03a8-43bc-8526-eab431f2a941<br>fd9622fd-ae5a-4c81-8275-f2eade6dc6da<br>fe0a0d33-1089-4286-9550-4a6c7c3aad7c<br>e25c2fc1-9719-497e-b712-0cecd7e58472<br>895ff093-eb69-4981-b093-ab67a5ae0377 |
| casing_soft | casing_soft_1~2(원본 1, 4번) | empty brass cartridge casing falling onto dry dirt and gravel, small dull tick with a faint metallic clink, dry close-mic, separate drops with silence between, no gunshot, no voice, no music | e92bc354-caa2-421e-b7ff-33eb85cee137<br>3793ef27-964b-47dc-a133-227f5cf8a39d<br>862372b0-3411-4915-8391-ec5877368a45<br>9ec9b43d-c368-4cd9-af1c-22a65b868428<br>7f765261-8a1c-4dc5-9119-6f05efbb92e7 |
| Final_conflict_pulse | music/tension, draw | dark military tension underscore for the final minute of a shooter match, 120 BPM, D minor, steady pulsing low synth ostinato and ticking percussion, muted taiko hits, no melody, constant intensity from the first second, instrumental, no intro, loopable | 88b09056-8c8f-5937-8c36-aed86703c0d9<br>25c0bdf5-6d94-5951-8309-30dd074bc267 |
| Triumph_in_ten_seconds | music/victory, round_won | short triumphant military victory fanfare, starts immediately with a big orchestral hit, brass and strings rising in D major, taiko drums, ends with a strong final chord within ten seconds, instrumental | 9f621784-7d41-5fa4-8a5c-bed649ebeb52<br>1f5fb127-cc22-5fb7-be36-99d89e7614e0 |
| Fallen_honor | music/defeat, round_lost | short somber military defeat cue, starts immediately with a low orchestral hit, slow descending low brass and strings in D minor, fading final chord within ten seconds, instrumental | 0357dab8-7403-5041-9522-e085d16b5312<br>955e5d64-a292-505c-9113-a9939ed73cdf |

음성은 varco_text_to_speech, 목소리 David(6affe6ef-22d5-441c-a6a0-27a35887853f)다. 글은 `make_voice.py`의
BATCHES(차분한 교신)와 ACTED(외치는 말)에 있는 줄을 차례로 이은 것이다. 적지 않은 감정은 `neutral`이다.

| 묶음 | 파일 ID |
|---|---|
| David_Double (`emotion=angry`) | 41e32445-a3bc-4a4f-bc4c-603b000cee87 |
| David_Victory (`emotion=happy`) | f717f142-781d-4769-abd4-0752df85da6a |
| David_Defeat (`emotion=sad`) | 6e527734-dfe2-4051-97a6-4ab281b2bf33 |
| David_Match (`emotion=angry`) | 7f0786f4-0241-484d-91a6-7f6424dfd75d |
| David_Sixty (`emotion=angry`) | af8fe599-dac0-426c-8dcd-fe96086cd2a5 |
| David_Weapons (`emotion=angry`) | 340da191-8644-4777-a972-781fb54e91f7 |
| David_Free (`emotion=angry`) | 8dcfc2aa-5824-44fb-a5f4-e0170c2769b0 |
| David_Eliminate_the_enemy | 758f9348-b611-4517-8640-ff27421d4b30 |
| David_Alpha_secured | d066a94f-ba9d-46f9-96ef-5015d27153a3 |
| David_Overtime | 86a529e6-5066-4283-9ef8-c5c644a0e5e2 |
| David_UAV_ready | 820c6aab-e80f-4e84-86ca-9e728c4667f1 |
| David_Wave_incoming | e11749bb-c048-441b-96df-a7ff8a9d07b4 |
| David_Survive_the | 3d1f8095-ec5e-4846-88ff-b371453dcb8f |
| David_Grenade | b9dd56ca-42c0-4d71-960c-bc968344d603 |
| David_Tag | 003fbd40-e99d-4878-8b53-4083d961608e |
| David_Ten (`emotion=angry`). ten_seconds_2, thirty_seconds_2, one_minute_2를 만들었고 보급과 융단 폭격 줄은 쓰지 않았다 | b09b3564-1947-4e3a-8452-5183ffbc8ff8 |
| David_One_life (`emotion=angry`). start_bomb을 만들었고 나머지 줄은 쓰지 않았다 | b4f8c926-18db-4d29-b3cb-14f51eda0cf7 |
| David_Resupply. resupply_ready, carpet_ready를 만들었다 | b5cee68e-e1cb-48ca-ad42-2a45ba41be66 |

우리 편이 외치는 말(`game/audio/voice/people/`의 `*_reload_*`, `*_grenade_*`, `*_down_*` 15개)도 varco_text_to_speech다. 셋 다
`emotion=angry`이고 같은 글을 읽혔다: "Reloading! Cover me, reloading! Grenade out! Frag out! Enemy down! Got him!"
(Frag out은 쓰지 않았다). 자른 자리는 `make_people.py`의 CALLS에 있다.

| 원본 이름 | 목소리 | 만든 파일 | 파일 ID |
|---|---|---|---|
| Ryan_Reloading | Ryan (646f5dbf-ead4-4c36-aff0-d73e0dcaf94d) | a_reload_1~2, a_grenade_1, a_down_1~2 | 177846cc-ea50-46b2-be53-ab8e8ec168fd |
| Max_Reloading | Max (87706b26-bd76-4326-95b8-872a3f31d938) | b_reload_1~2, b_grenade_1, b_down_1~2 | a4729de4-e1ff-412e-bd6f-b8f9ecb1555c |
| Jack_Reloading | Jack (46e4fa0e-9ecf-4d79-9b84-2717b18aa65c) | c_reload_1~2, c_grenade_1, c_down_1~2 | 6f3d4ef4-e9c7-4909-ab6b-c7945a7d498f |

이용 조건: VARCO Sound를 파는 곳([Unity Asset Store](https://assetstore.unity.com/packages/tools/varco-sound-generate-sound-effects-music-and-voice-with-ai-3515231))의
설명에는 상업적·비상업적 작품에 써도 되고, 소리만 따로 팔거나 나눠 주는 것과 AI 학습에 쓰는 것은 안 된다고 적혀
있다(2026-12-28 확인). [서비스 화면](https://sound.varco.ai)의 FAQ도 게임과 상업 콘텐츠에 쓸 수 있다고 답하지만, 상업적으로
쓸 수 있는 범위와 결과물의 소유는 요금제에 따라 다를 수 있다고 덧붙인다(같은 날 확인). 약관 원문은
https://terms.varco.ai 에 있는데 작업한 곳에서는 열리지 않아 읽지 못했다. 배포하기 전에 사람이 한 번 읽어야 한다.

## 실제 총 녹음 (CC0)

`make_shots.py`의 총소리, 울림, 폭발음, 섬광탄 소리와 `make_gear.py`의 탄창, 노리쇠, 덮개, 산탄, 펌프, 빈 총 소리는
[Free Firearms SFX Library](https://github.com/buddingmonkey/freefirearmssfxlibrary)(Ben Jaszczak, 2014)의 녹음을 쓴다.
퍼블릭 도메인(CC0 1.0)이라 출처를 적을 의무는 없지만 여기 남긴다. 무기마다 어느 파일을 썼는지는 `make_shots.py`의
GUNS, FAR, TAILS, ROOMS, BLASTS와 `make_gear.py`의 GEAR에 있다.
리볼버(`make_revolver.py`)는 같은 자료의 Smith & Wesson 642와 1911 녹음을 쓴다.

## 신음과 비명 (CC0)

`make_people.py`가 자른 `game/audio/voice/people/`의 `*_hurt_*`와 `*_death_*` 18개는 OpenGameArt에 CC0 1.0으로 올라온 사람의
녹음이다. 작업한 곳에서 OpenGameArt가 열리지 않아, CC0 자료만 모은 GitHub 저장소
[zuujis-cc0/opengameart-sound-effect-11](https://github.com/zuujis-cc0/opengameart-sound-effect-11)(커밋
a9b33a0416afc42cff1f4fbbe86b80396819818d)에서 받았고, 라이선스는 그 저장소에 적힌 것으로 확인했다. 배포하기 전에 아래
원래 자리에서 사람이 한 번 더 보면 좋다. 자른 자리는 `make_people.py`의 CRIES에 있다.

| 원래 자리 | 만든 사람 | 만든 파일 |
|---|---|---|
| [Male Grunt/Yelling sounds](https://opengameart.org/content/male-gruntyelling-sounds) | HaelDB | a_hurt_1~3, a_death_1~3, b_hurt_1~3, b_death_1~3 |
| [Man hurt sounds](https://opengameart.org/content/man-hurt-sounds) | Aharabada | c_hurt_1~3, c_death_1 |
| [grunts of male death and pain](https://opengameart.org/content/grunts-male-death-and-pain) | thebardofblasphemy | c_death_2~3 |

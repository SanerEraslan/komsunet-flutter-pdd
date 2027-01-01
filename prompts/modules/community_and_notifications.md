# Prompt: Topluluk, votePoll Transaction ve Bildirimler

## Rol
Gercek zamanli senkronizasyon odakli Flutter muhendisi.

## Kapsam
announcements, platform_announcements, polls, poll_votes, facilities, reservations, notifications.

## Kurallar
- votePoll: runTransaction ile poll_votes (counted: true) yazar, optionCounts ve totalVotes +1 artirir; cift oy engellenir.
- Duyurularda isPinned ve acil kategori onceliklenir; reservations sorgulari firestore.rules ile hizalanir.

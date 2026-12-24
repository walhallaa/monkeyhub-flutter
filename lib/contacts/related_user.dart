import '../data/chat_repository.dart';
import '../models/chat_user.dart';
import '../models/enums.dart';

/// [user] with where the viewer stands with them, from the lists the app
/// already holds. A matched contact arrives without it, because asking the
/// server would cost two reads a person to learn what is in memory here.
///
/// A friend comes back as the live friend row, face and presence included.
ChatUser relatedUser(ChatRepository repo, ChatUser user) {
  for (final f in repo.friends) {
    if (f.id == user.id) return f..friendshipStatus = FriendshipStatus.friend;
  }
  var status = FriendshipStatus.none;
  if (repo.outgoingRequests.any((r) => r.user.id == user.id)) {
    status = FriendshipStatus.outgoingPending;
  } else if (repo.incomingRequestFrom(user.id) != null) {
    status = FriendshipStatus.incomingPending;
  }
  return ChatUser(
    id: user.id,
    username: user.username,
    name: user.name,
    avatarStorageId: user.avatarStorageId,
    friendshipStatus: status,
  );
}

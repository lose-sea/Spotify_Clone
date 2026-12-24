package model

type Track struct {
	SongID     string `json:"songId"`
	Name       string `json:"name"`
	ArtistID   string `json:"artistId"`
	ArtistName string `json:"artistName"`
	AlbumID    string `json:"albumId"`
	AlbumName  string `json:"albumName"`
	CoverURL   string `json:"coverURL"`
	DurationMs int64  `json:"durationMs"`
}

type UserStatus struct {
	Emoji     string `json:"emoji"`
	Text      string `json:"text"`
	IsBusy    bool   `json:"isBusy"`
	UpdatedAt int64  `json:"updatedAtMs"`
}

type NowPlaying struct {
	Track       *Track `json:"track,omitempty"`
	IsPlaying   bool   `json:"isPlaying"`
	PositionMs  int64  `json:"positionMs"`
	Visibility  string `json:"visibility"`
	Incognito   bool   `json:"incognito"`
	UpdatedAtMs int64  `json:"updatedAtMs"`
}

type UserDTO struct {
	UserID       int64       `json:"userId"`
	Username     string      `json:"username"`
	Nickname     string      `json:"nickname"`
	Email        string      `json:"email,omitempty"`
	Bio          string      `json:"bio"`
	IsOnline     bool        `json:"isOnline"`
	IsFollowing  bool        `json:"isFollowing"`
	IsFollowedBy bool        `json:"isFollowedBy"`
	IsFriend     bool        `json:"isFriend"`
	IsBlocked    bool        `json:"isBlocked"`
	FollowerCnt  int64       `json:"followerCount"`
	FollowingCnt int64       `json:"followingCount"`
	FriendCnt    int64       `json:"friendCount"`
	Status       *UserStatus `json:"status,omitempty"`
	NowPlaying   *NowPlaying `json:"nowPlaying,omitempty"`
	LastSeenMs   int64       `json:"lastSeenMs"`
}

type AuthResponse struct {
	AccessToken  string  `json:"accessToken"`
	RefreshToken string  `json:"refreshToken"`
	User         UserDTO `json:"user"`
}

type MessageDTO struct {
	MessageID      int64                  `json:"messageId"`
	ConversationID int64                  `json:"conversationId,omitempty"`
	RoomID         int64                  `json:"roomId,omitempty"`
	ClientMsgID    string                 `json:"clientMsgId"`
	SenderID       int64                  `json:"senderId"`
	SenderName     string                 `json:"senderName"`
	SenderUsername string                 `json:"senderUsername"`
	Type           string                 `json:"type"` // text | track_share | room_invite | system
	Body           string                 `json:"body"`
	Payload        map[string]interface{} `json:"payload,omitempty"`
	CreatedAtMs    int64                  `json:"createdAtMs"`
}

type ConversationDTO struct {
	ConversationID int64       `json:"conversationId"`
	Peer           UserDTO     `json:"peer"`
	LastMessage    *MessageDTO `json:"lastMessage,omitempty"`
	UnreadCount    int64       `json:"unreadCount"`
	UpdatedAtMs    int64       `json:"updatedAtMs"`
}

type RoomMemberDTO struct {
	UserID   int64  `json:"userId"`
	Username string `json:"username"`
	Nickname string `json:"nickname"`
	IsHost   bool   `json:"isHost"`
	IsOnline bool   `json:"isOnline"`
	JoinedMs int64  `json:"joinedAtMs"`
}

type RoomQueueItemDTO struct {
	ItemID      int64  `json:"itemId"`
	Track       Track  `json:"track"`
	AddedByID   int64  `json:"addedById"`
	AddedByName string `json:"addedByName"`
	CreatedAtMs int64  `json:"createdAtMs"`
}

type RoomDTO struct {
	RoomID       int64              `json:"roomId"`
	Name         string             `json:"name"`
	InviteCode   string             `json:"inviteCode"`
	Privacy      string             `json:"privacy"`     // public | friends | private
	ControlMode  string             `json:"controlMode"` // host_only | everyone
	HostUserID   int64              `json:"hostUserId"`
	HostName     string             `json:"hostName"`
	CurrentTrack *Track             `json:"currentTrack,omitempty"`
	IsPlaying    bool               `json:"isPlaying"`
	PositionMs   int64              `json:"positionMs"`
	StateVersion int64              `json:"stateVersion"`
	UpdatedAtMs  int64              `json:"updatedAtMs"`
	MemberCount  int                `json:"memberCount"`
	Members      []RoomMemberDTO    `json:"members,omitempty"`
	Queue        []RoomQueueItemDTO `json:"queue,omitempty"`
	IsClosed     bool               `json:"isClosed"`
}

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get splashBrand => 'MONKEYHUB';

  @override
  String get bootErrorTitle => 'Serveur inaccessible';

  @override
  String get bootErrorBody => 'Convex ne s’est pas initialisé.';

  @override
  String get bootErrorRetry => 'Réessayer';

  @override
  String get incomingCallNotificationTitle => 'Appel entrant';

  @override
  String get incomingCallFallbackCaller => 'Quelqu’un t’appelle';

  @override
  String get settingsLanguageRowLabel => 'LANGUE';

  @override
  String get languageScreenTitle => 'langue.';

  @override
  String get languageScreenSubtitle =>
      'choisis la langue des menus et des messages de l’app';

  @override
  String get languageOptionSystem => 'SYSTÈME';

  @override
  String get languageOptionSystemSub => 'utilise la langue de ton appareil';

  @override
  String get languageOptionEnglish => 'ENGLISH';

  @override
  String get languageOptionTurkish => 'TÜRKÇE';

  @override
  String get languageScreenActiveBadge => 'ACTIF';

  @override
  String get languageValueSystem => 'Système';

  @override
  String get languageValueEnglish => 'English';

  @override
  String get languageValueTurkish => 'Türkçe';

  @override
  String get roomScreenAskGrownUpFailedSnack =>
      'Impossible de demander pour l’instant. Réessaie';

  @override
  String get roomScreenGateSendMessages => 'envoyer des messages ici';

  @override
  String get roomScreenGateSendMedia =>
      'envoyer des photos ou des messages vocaux';

  @override
  String roomScreenMaxSelectionSnack(Object max) {
    return 'Jusqu’à $max à la fois';
  }

  @override
  String roomScreenDeleteMessageHeadline(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer $count messages',
      one: 'Supprimer le message',
    );
    return '$_temp0';
  }

  @override
  String get roomScreenDeleteConfirmBody =>
      'Ça les supprime pour tout le monde dans cette conversation. C’est irréversible.';

  @override
  String get roomScreenDeleteConfirmBodyOne =>
      'Ça le supprime pour tout le monde dans cette conversation. C’est irréversible.';

  @override
  String get roomScreenDeleteConfirmButton => 'Supprimer pour tout le monde';

  @override
  String get roomScreenJumpFailedSnack => 'Impossible d’aller à ce message';

  @override
  String get roomScreenUnreadDivider => 'Messages non lus';

  @override
  String roomScreenJumpToMentionSemanticLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Aller à tes mentions, $count non vues',
      one: 'Aller à ta mention, 1 non vue',
    );
    return '$_temp0';
  }

  @override
  String get roomScreenMentionsClearedToast => 'Mentions marquées comme vues';

  @override
  String get roomScreenViewOnceAlreadyViewed =>
      'Tu as déjà ouvert cette photo.';

  @override
  String get roomScreenViewOnceGone => 'Cette photo n’est plus disponible.';

  @override
  String get roomScreenViewOnceNetworkError =>
      'Impossible de charger cette photo.';

  @override
  String get roomScreenFileReadFailedSnack => 'Impossible de lire ce fichier';

  @override
  String roomScreenFileSizeCapSnack(Object size) {
    return 'Les fichiers sont limités à $size';
  }

  @override
  String get roomScreenRoomGone => 'Salon disparu';

  @override
  String get roomScreenCopiedSnack => 'Copié';

  @override
  String get roomScreenNameCopiedSnack => 'Nom copié';

  @override
  String get roomScreenPinLimitSnack =>
      'Trop de messages épinglés. Désépingle-en un d’abord';

  @override
  String get roomScreenPinFailedSnack => 'Impossible d’épingler ça';

  @override
  String get roomScreenReportSentSnack =>
      'Signalement envoyé en toute discrétion. La personne ne sera pas informée.';

  @override
  String get roomScreenDeselectMessageSemantic => 'Désélectionner le message';

  @override
  String get roomScreenSelectMessageSemantic => 'Sélectionner le message';

  @override
  String roomScreenMemberCountBadge(Object count) {
    return '$count DEDANS';
  }

  @override
  String roomScreenTtlSeconds(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count secondes',
      one: '$count seconde',
    );
    return '$_temp0';
  }

  @override
  String roomScreenTtlMinutes(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes',
      one: '$count minute',
    );
    return '$_temp0';
  }

  @override
  String roomScreenTtlHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count heures',
      one: '$count heure',
    );
    return '$_temp0';
  }

  @override
  String roomScreenEphemeralNotice(Object ttl) {
    return 'Ce salon est éphémère. Les messages disparaissent après $ttl, lus ou non.';
  }

  @override
  String roomScreenThreadFoldCount(Object count) {
    return '$count messages';
  }

  @override
  String get roomScreenSecretSpaceTitle => 'Espace secret';

  @override
  String get roomScreenSecretSpaceBody =>
      'Les messages de ce salon sont éphémères. Ils sont automatiquement supprimés selon les règles de sécurité du salon.';

  @override
  String get roomReadOnlyFooter =>
      'Ce salon est en lecture seule. Seul MonkeyHub y publie.';

  @override
  String get roomScreenAutoDeleteTitle => 'Suppression auto';

  @override
  String get roomScreenAutoDeleteVaries => 'Variable';

  @override
  String get roomScreenAutoDeleteTimed => 'Minuté';

  @override
  String get roomScreenNoCaptureTitle => 'Sans capture';

  @override
  String get roomScreenNoCaptureSubtitle => 'Captures d\'écran restreintes';

  @override
  String get roomScreenMorePrivacyTitle => 'Encore plus de confidentialité';

  @override
  String get roomScreenMorePrivacySubtitle =>
      'Profite de fonctionnalités de sécurité supplémentaires, en plus de notre engagement déjà fort pour la confidentialité.';

  @override
  String get roomScreenNoMessagesTitle => 'Aucun message';

  @override
  String get roomScreenNoMessagesSubtitle =>
      'Lance la conversation en envoyant un message';

  @override
  String get roomScreenViewProfilePictureSemantic => 'Voir la photo de profil';

  @override
  String get roomScreenViewRoomPictureSemantic => 'Voir la photo du salon';

  @override
  String get messageBubbleFileFallbackName => 'Document';

  @override
  String get messageBubbleAttachmentStatusFailed => 'Échec';

  @override
  String get messageBubbleAttachmentStatusSending => 'Envoi…';

  @override
  String get messageBubbleViewOnceOpened => 'Ouverte';

  @override
  String get messageBubbleViewOnceExpired => 'Expirée';

  @override
  String get messageBubbleViewOnceLabel => 'Vue unique';

  @override
  String get messageBubbleViewOnceTapToView => 'Touche pour voir';

  @override
  String get messageBubbleViewOncePhotoLabel => 'Photo';

  @override
  String get messageBubbleViewOnceSemanticLabel =>
      'Photo à vue unique, touche pour voir';

  @override
  String get messageBubblePlayOnceLabel => 'Lecture unique';

  @override
  String get messageBubblePlayOnceTapToPlay => 'Touchez pour lire';

  @override
  String get messageBubblePlayOncePlayed => 'Lu';

  @override
  String get messageBubblePlayOnceVoiceSemanticLabel =>
      'Message vocal à lecture unique, touchez pour lire';

  @override
  String get messageBubblePlayOnceVideoNoteSemanticLabel =>
      'Note vidéo à lecture unique, touchez pour lire';

  @override
  String get replyIndicatorPlayOnceVoiceLabel =>
      'Message vocal · lecture unique';

  @override
  String get replyIndicatorPlayOnceVideoNoteLabel =>
      'Note vidéo · lecture unique';

  @override
  String get roomScreenPlayOnceVoiceAlreadyPlayed =>
      'Tu as déjà écouté ce message vocal.';

  @override
  String get roomScreenPlayOnceVoiceGone =>
      'Ce message vocal n’est plus disponible.';

  @override
  String get roomScreenPlayOnceVoiceNetworkError =>
      'Impossible de charger ce message vocal.';

  @override
  String get roomScreenPlayOnceVideoNoteAlreadyPlayed =>
      'Tu as déjà regardé cette note vidéo.';

  @override
  String get roomScreenPlayOnceVideoNoteGone =>
      'Cette note vidéo n’est plus disponible.';

  @override
  String get roomScreenPlayOnceVideoNoteNetworkError =>
      'Impossible de charger cette note vidéo.';

  @override
  String get messageBubbleRetrySendingSemanticLabel => 'Réessayer l\'envoi';

  @override
  String get messageBubbleDiscardSemanticLabel => 'Supprimer';

  @override
  String get profileScreenAccountSection => 'COMPTE';

  @override
  String get profileScreenAddEmailPlaceholder => 'ajouter un e-mail';

  @override
  String get profileScreenAddEmailTitle => 'ajouter un e-mail ?';

  @override
  String get profileScreenAddNameTitle => 'ajouter un nom ?';

  @override
  String profileScreenApprovalsCountWaiting(Object count) {
    return '$count en attente';
  }

  @override
  String get profileScreenApprovalsLabel => 'APPROBATIONS';

  @override
  String get profileScreenApprovalsNothingWaiting => 'rien en attente';

  @override
  String get profileScreenApproveAction => 'APPROUVER';

  @override
  String get profileScreenBlockAction => 'BLOQUER';

  @override
  String get profileScreenBlockedDmWiped =>
      'bloqué et DM supprimé. cette personne ne sera pas prévenue.';

  @override
  String get profileScreenBlockedOnly =>
      'bloqué. cette personne ne sera pas prévenue.';

  @override
  String get profileScreenBlockedUsers => 'UTILISATEURS BLOQUÉS';

  @override
  String get profileScreenCancelAction => 'ANNULER';

  @override
  String get profileScreenCancelRequestAction => 'ANNULER LA DEMANDE';

  @override
  String get profileScreenChangeAction => 'MODIFIER';

  @override
  String get profileScreenChangeEmailTitle => 'modifier l\'e-mail ?';

  @override
  String get profileScreenChangeNameTitle => 'modifier le nom ?';

  @override
  String get profileScreenChangeProfilePictureSemantic =>
      'modifier la photo de profil';

  @override
  String get profileScreenChangeRecoveryPhrase =>
      'MODIFIER LA PHRASE DE RÉCUPÉRATION';

  @override
  String get profileScreenChooseFromLibrary => 'CHOISIR DANS LA GALERIE';

  @override
  String get profileScreenCouldNotSaveImage =>
      'impossible d\'enregistrer l\'image.';

  @override
  String get profileScreenDeleteAccount => 'SUPPRIMER LE COMPTE';

  @override
  String get profileScreenEmailHint =>
      'facultatif, jamais visible par personne';

  @override
  String get profileScreenEmailSectionLabel => 'E-MAIL';

  @override
  String get profileScreenErrorAlreadyFriends => 'vous êtes déjà amis.';

  @override
  String get profileScreenErrorGeneric => 'impossible de faire ça.';

  @override
  String get profileScreenErrorNotAccepting =>
      'cette personne n\'accepte pas de demandes d\'ami en ce moment.';

  @override
  String get profileScreenErrorRequestAlreadyReceived =>
      'cette personne t\'a déjà envoyé une demande. Regarde tes demandes.';

  @override
  String get profileScreenErrorRequestAlreadySent => 'demande déjà envoyée.';

  @override
  String get profileScreenErrorUnblockFirst =>
      'tu as bloqué cette personne. Débloque-la d\'abord.';

  @override
  String get profileScreenErrorUserNotFound =>
      'ce n\'est pas possible pour l\'instant.';

  @override
  String get profileScreenNameNotSaved =>
      'Impossible d\'enregistrer votre nom. Veuillez réessayer.';

  @override
  String get profileScreenFamilyAddChild => 'ajouter un enfant';

  @override
  String profileScreenFamilyChildCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count enfants',
      one: '$count enfant',
    );
    return '$_temp0';
  }

  @override
  String get profileScreenFamilyLabel => 'FAMILLE';

  @override
  String get profileScreenFriendsChip => 'AMIS';

  @override
  String get profileScreenGrownUpOnlyNote =>
      'Seul un grand peut faire ça : il faut son code ou son mot de passe.';

  @override
  String get profileScreenGuardiansCanSee =>
      'Ils peuvent voir quand tu es en ligne et à qui tu parles.';

  @override
  String get profileScreenHandPhoneBack => 'RENDRE CE TÉLÉPHONE';

  @override
  String get profileScreenIncomingRequestChip => 'DEMANDE REÇUE';

  @override
  String get profileScreenJustTappedAction => 'TOUCHÉ PAR ERREUR';

  @override
  String get settingsScreenSectionHelpAndLegal => 'AIDE ET MENTIONS LÉGALES';

  @override
  String get settingsScreenLicence => 'LICENCE';

  @override
  String get profileScreenLinkedAccountsLabel => 'COMPTES LIÉS';

  @override
  String get profileScreenLinkedAccountsNone => 'Aucun compte lié';

  @override
  String get profileScreenMyGrownUps => 'MES GRANDES PERSONNES';

  @override
  String get profileScreenNameHint => 'comment le salon te verra';

  @override
  String get profileScreenChangeUsernameTitle =>
      'changer de nom d’utilisateur ?';

  @override
  String get profileScreenChangeUsernameWarning =>
      'C’est avec ça que tu te connectes, donc tu saisiras le nouveau à partir de maintenant. Ton ancien nom d’utilisateur est libéré et quelqu’un d’autre peut le prendre, et tu ne pourras plus le changer pendant 30 jours. Les anciens messages qui te mentionnaient gardent l’ancien nom.';

  @override
  String get profileScreenUsernameHint => 'comment tes amis te trouvent';

  @override
  String profileScreenUsernameLockedUntil(String date) {
    return 'Modifiable à nouveau le $date';
  }

  @override
  String get profileScreenUsernamePasswordTitle =>
      'confirme que c’est bien toi';

  @override
  String get profileScreenUsernamePasswordAction =>
      'CHANGER DE NOM D’UTILISATEUR';

  @override
  String get profileScreenUsernameProviderTitle => 'confirme avec ta connexion';

  @override
  String profileScreenUsernameChanged(String username) {
    return 'Tu es maintenant @$username.';
  }

  @override
  String get profileScreenUsernameNotSaved =>
      'Impossible de changer ton nom d’utilisateur. Réessaie.';

  @override
  String get usernameStatusChecking => 'vérification…';

  @override
  String get usernameStatusAvailable => 'disponible';

  @override
  String get usernameStatusTaken => 'déjà pris';

  @override
  String get usernameStatusReserved => 'indisponible';

  @override
  String get usernameStatusInvalid => '1–32 caractères';

  @override
  String get usernameStatusUnknown => 'vérification impossible';

  @override
  String get profileScreenNobodyLookingAfter =>
      'personne ne s’occupe encore de ce compte';

  @override
  String get profileScreenNotAcceptingRequestsAction =>
      'N’ACCEPTE PAS LES DEMANDES';

  @override
  String get profileScreenNotConnectedChip => 'AUCUN LIEN';

  @override
  String get profileScreenOpenDmAction => 'OUVRIR LE DM';

  @override
  String get profileScreenPhotoPermissionDenied => 'permission photo refusée.';

  @override
  String get settingsScreenPrivacyPolicy => 'POLITIQUE DE CONFIDENTIALITÉ';

  @override
  String get profileScreenPrivacySection => 'CONFIDENTIALITÉ';

  @override
  String get profileScreenProfilePictureTitle => 'PHOTO DE PROFIL';

  @override
  String get profileScreenRedactedFriend =>
      'certains champs sont masqués par ses paramètres.';

  @override
  String get profileScreenRedactedStranger =>
      'vue limitée. Cette personne partage plus avec ses amis.';

  @override
  String get profileScreenReportAction => 'SIGNALER';

  @override
  String get profileScreenReportSent =>
      'signalement envoyé en privé. la personne ne sera pas prévenue.';

  @override
  String get profileScreenRequestPendingChip => 'DEMANDE EN ATTENTE';

  @override
  String get profileScreenSaveAction => 'ENREGISTRER';

  @override
  String get profileScreenSavedToPhotos => 'enregistré dans les photos.';

  @override
  String get profileScreenSaveToPhotos => 'ENREGISTRER DANS LES PHOTOS';

  @override
  String get profileScreenSendRequestAction => 'ENVOYER UNE DEMANDE';

  @override
  String get profileScreenSetUpRecoveryPhrase =>
      'CONFIGURER LA PHRASE DE RÉCUPÉRATION';

  @override
  String get profileScreenSignOut => 'SE DÉCONNECTER';

  @override
  String get profileScreenTakeSelfie => 'PRENDRE UN SELFIE';

  @override
  String get profileScreenTapAgainToConfirmDelete =>
      'APPUIE ENCORE POUR CONFIRMER LA SUPPRESSION';

  @override
  String get settingsScreenTermsOfService => 'CONDITIONS D’UTILISATION';

  @override
  String get profileScreenThisPhoneSection => 'CE TÉLÉPHONE';

  @override
  String get profileScreenUnfriendAction => 'RETIRER DES AMIS';

  @override
  String get profileScreenViewProfilePictureSemantic =>
      'afficher la photo de profil';

  @override
  String get profileScreenVisibilityPreferences => 'PRÉFÉRENCES DE VISIBILITÉ';

  @override
  String get cameraEditorScreenCropPresetFree => 'Libre';

  @override
  String get cameraEditorScreenCropPresetOriginal => 'Orig.';

  @override
  String get cameraEditorScreenCancelCropSemanticLabel =>
      'Annuler le recadrage';

  @override
  String get cameraEditorScreenDiscardPhotoSemanticLabel =>
      'Abandonner la photo';

  @override
  String get cameraEditorScreenUndoSemanticLabel => 'Annuler';

  @override
  String get cameraEditorScreenRedoSemanticLabel => 'Rétablir';

  @override
  String get cameraEditorScreenResetCropSemanticLabel =>
      'Réinitialiser le recadrage';

  @override
  String get cameraEditorScreenRotateSemanticLabel => 'Pivoter';

  @override
  String get cameraEditorScreenCropSemanticLabel => 'Recadrer';

  @override
  String get cameraEditorScreenHeicUnsupportedMessage =>
      'Ce navigateur ne peut pas ouvrir les photos HEIC';

  @override
  String get cameraEditorScreenImageLoadFailedMessage =>
      'Impossible d’ouvrir cette image';

  @override
  String get cameraEditorScreenCropDoneButton => 'Terminé';

  @override
  String get cameraEditorScreenRetakeSemanticLabel => 'Reprendre la photo';

  @override
  String get cameraEditorScreenPenPutAwaySemanticLabel => 'Ranger le stylo';

  @override
  String get cameraEditorScreenPenDrawSemanticLabel => 'Dessiner sur la photo';

  @override
  String get cameraEditorScreenSendingButton => 'Envoi…';

  @override
  String get cameraEditorScreenSendButton => 'Envoyer';

  @override
  String get cameraEditorScreenViewOnceNote =>
      'Disparaît après la première ouverture';

  @override
  String get cameraEditorScreenClearDrawingSemanticLabel => 'Effacer le dessin';

  @override
  String get cameraEditorScreenViewOnceOnSemanticLabel =>
      'Vue unique : activée';

  @override
  String get cameraEditorScreenViewOnceOffSemanticLabel =>
      'Vue unique : désactivée';

  @override
  String get cameraEditorScreenHdOnSemanticLabel => 'HD : activé';

  @override
  String get cameraEditorScreenHdOffSemanticLabel => 'HD : désactivé';

  @override
  String get cameraEditorScreenHdNote => 'Envoi en pleine résolution';

  @override
  String get cameraEditorScreenInkColorSemanticLabel => 'Couleur d’encre';

  @override
  String get glassScreenPanelLooks => 'Styles';

  @override
  String get glassScreenPanelBottomBar => 'Barre du bas';

  @override
  String get glassScreenPanelOtherSurfaces => 'Autres surfaces';

  @override
  String get glassScreenPanelBarLayout => 'Disposition de la barre';

  @override
  String get glassScreenTitle => 'verre.';

  @override
  String get glassScreenSubtitle =>
      'la part de ce qu’il y a derrière qui transparaît';

  @override
  String glassScreenSaveSlotsFull(Object max) {
    return 'Tous les $max emplacements sont pleins';
  }

  @override
  String get glassScreenSaveCurrentAs => 'Enregistrer sous…';

  @override
  String get glassScreenResetEveryDial => 'Réinitialiser tous les réglages';

  @override
  String glassScreenResetToPreset(Object name) {
    return 'Réinitialiser sur $name';
  }

  @override
  String get glassScreenSurfacesNote =>
      'La barre de saisie, les en-têtes, les boutons d’appel : tout ce qui se trouve au-dessus du texte plutôt qu’au-dessus du contenu qui défile';

  @override
  String get glassScreenMatchBottomBar => 'Assortir à la barre du bas';

  @override
  String get glassScreenPresetEditedSubtitle =>
      'Modifié. Enregistre-le comme nouveau style, ou réinitialise-le';

  @override
  String get glassScreenCustomPresetName => 'Personnalisé';

  @override
  String get glassScreenUnsavedSubtitle =>
      'Non enregistré. Donne-lui un nom pour le garder';

  @override
  String get glassScreenSaveDialogTitle => 'Enregistrer ce look sous';

  @override
  String get glassScreenNoRoomToast =>
      'Plus de place. Supprime d\'abord un look';

  @override
  String get glassScreenRenameDialogTitle => 'Renommer';

  @override
  String glassScreenDeleteConfirmTitle(Object name) {
    return 'Supprimer $name ?';
  }

  @override
  String get glassScreenDeleteConfirmBody =>
      'Le look reste à l\'écran, il perd juste son nom.';

  @override
  String get glassScreenKeepButton => 'Garder';

  @override
  String get glassScreenDeleteButton => 'Supprimer';

  @override
  String get glassScreenNameHint => 'Soirée tardive';

  @override
  String get glassScreenCancelButton => 'Annuler';

  @override
  String get glassScreenSaveButton => 'Enregistrer';

  @override
  String get glassScreenPreviewRoomName => '# balcon';

  @override
  String get glassScreenPreviewOnlineCount => '4 en ligne';

  @override
  String get glassScreenPreviewMessageHint => 'message';

  @override
  String get glassScreenPreviewCollapseLabel => 'réduire l\'aperçu';

  @override
  String get glassScreenPreviewExpandLabel => 'agrandir l\'aperçu';

  @override
  String get glassScreenPreviewBadge => 'Aperçu';

  @override
  String get glassScreenBuiltInLabel => 'Intégré';

  @override
  String glassScreenOverwriteTooltip(Object name) {
    return 'Écraser $name';
  }

  @override
  String glassScreenRenameTooltip(Object name) {
    return 'Renommer $name';
  }

  @override
  String glassScreenDeleteTooltip(Object name) {
    return 'Supprimer $name';
  }

  @override
  String glassScreenResetTooltip(Object label) {
    return 'Réinitialiser $label';
  }

  @override
  String get glassScreenBackdropMsgDilan =>
      'a envoyé les photos du toit, les tuiles sont toutes fissurées';

  @override
  String get glassScreenBackdropMsgMert =>
      'ok mais qui amène vraiment l\'enceinte';

  @override
  String get glassScreenBackdropGroupFamily => 'famille';

  @override
  String get glassScreenBackdropMsgFamily =>
      'Anne : dîner à 20h, ne sois pas encore en retard';

  @override
  String get glassScreenBackdropMsgZeynep => 'je suis dehors';

  @override
  String get glassScreenBackdropMsgKerem =>
      'l\'endroit du coin fait du bon café';

  @override
  String get glassScreenBackdropGroupWork => 'travail';

  @override
  String get glassScreenBackdropMsgWork =>
      'le standup passe à 10h30 pour le reste de la semaine';

  @override
  String get glassScreenBackdropMsgElif =>
      'pas possible. renvoie-le, je l\'ai perdu';

  @override
  String get glassScreenBackdropMsgBaran => 'atterri 👍';

  @override
  String get glassScreenBackdropMsgAyse =>
      'le chat a appris à ouvrir la porte du balcon';

  @override
  String get glassScreenBackdropMsgCan => 'à samedi alors';

  @override
  String replyIndicatorInReplyToSemanticLabel(Object name) {
    return 'en réponse à $name';
  }

  @override
  String get replyIndicatorViewOnceLabel => 'Photo · vue unique';

  @override
  String get replyIndicatorVoiceMessageLabel => 'Message vocal';

  @override
  String get replyIndicatorDocumentLabel => 'Document';

  @override
  String get replyIndicatorMessageRemoved => 'Message supprimé';

  @override
  String get threadOverlayMessageNotFound =>
      'Impossible de retrouver ce message dans ce fil';

  @override
  String get threadOverlayReplyTargetNotFound =>
      'Impossible de trouver le fil auquel répondre';

  @override
  String get threadOverlayStillSending =>
      'Toujours en cours d\'envoi. Réessaie dans une seconde';

  @override
  String get threadOverlayCopiedToast => 'Copié';

  @override
  String get threadOverlayNameCopiedToast => 'Nom copié';

  @override
  String get threadOverlayCoordinatesCopiedToast => 'Coordonnées copiées';

  @override
  String get threadOverlayPinLimitToast =>
      'Trop de messages épinglés. Désépingle-en un d\'abord';

  @override
  String get threadOverlayPinFailedToast => 'Impossible d\'épingler ça';

  @override
  String get threadOverlayReportedToast => 'Signalé';

  @override
  String get threadOverlayUnavailable => 'fil indisponible';

  @override
  String get roomInfoScreenNameRequiredError => 'Le nom est requis';

  @override
  String get roomInfoScreenPasswordClearedSnackbar => 'Mot de passe supprimé';

  @override
  String get roomInfoScreenLeaveConfirmTitle => 'Quitter le salon ?';

  @override
  String get roomInfoScreenLeaveConfirmBody =>
      'Tu pourras le rejoindre s\'il reste ouvert.';

  @override
  String get roomInfoScreenLeaveConfirmButton => 'Quitter';

  @override
  String roomLeaveOwnerBody(String name) {
    return '$name deviendra propriétaire.';
  }

  @override
  String get roomLeaveOwnerChoose => 'Choisir quelqu\'un d\'autre';

  @override
  String get roomLeaveOwnerPickerTitle => 'Quitter et désigner';

  @override
  String get roomLeaveOwnerSearch => 'Rechercher des membres';

  @override
  String get roomLeaveOwnerNoMatch => 'Aucun membre trouvé';

  @override
  String get roomInfoScreenDeleteConfirmTitle => 'Supprimer le salon ?';

  @override
  String get roomInfoScreenDeleteConfirmBody =>
      'Tous les messages d\'ici disparaissent avec lui. C\'est définitif.';

  @override
  String get roomInfoScreenDeleteConfirmButton => 'Supprimer';

  @override
  String get roomInfoScreenEndConversationConfirmTitle =>
      'Mettre fin à cette conversation ?';

  @override
  String roomInfoScreenEndConversationConfirmBody(String peerName) {
    return '$peerName perd aussi cette conversation : tous les messages disparaissent pour vous deux. C\'est définitif.';
  }

  @override
  String get roomInfoScreenEndConversationConfirmButton => 'Terminer';

  @override
  String get roomInfoScreenEndConversationPeerFallback => 'L\'autre personne';

  @override
  String get roomInfoScreenConfirmCancelButton => 'ANNULER';

  @override
  String get roomInfoScreenErrorRoomExists =>
      'Un salon avec ce nom existe déjà';

  @override
  String get roomNameReservedError =>
      'Un nom de salon ne peut pas commencer par dm:';

  @override
  String get roomInfoScreenErrorNotOwner =>
      'Seul le propriétaire peut faire ça';

  @override
  String get roomInfoScreenErrorNotAuthorized => 'Tu n\'as pas la permission';

  @override
  String get roomInfoScreenErrorRoomNotFound => 'Ce salon a disparu';

  @override
  String get roomInfoScreenRoomGone => 'Salon disparu';

  @override
  String get roomInfoScreenNameLabel => 'NOM';

  @override
  String get roomInfoScreenNameHint => 'Nom du salon';

  @override
  String get roomInfoScreenDescriptionLabel => 'DESCRIPTION';

  @override
  String get roomInfoScreenDescriptionHint => 'Une ligne à propos du salon';

  @override
  String get roomInfoScreenVisibilityLabel => 'VISIBILITÉ';

  @override
  String get roomInfoScreenPublicTitle => 'public';

  @override
  String get roomInfoScreenPublicSub => 'tout le monde peut le trouver';

  @override
  String get roomInfoScreenPrivateTitle => 'privé';

  @override
  String get roomInfoScreenPrivateSub => 'sur invitation uniquement';

  @override
  String get roomInfoScreenMessageLifeLabel => 'DURÉE DE VIE DES MESSAGES';

  @override
  String roomInfoScreenTtlSeconds(Object value) {
    return '${value}s';
  }

  @override
  String roomInfoScreenTtlMinutes(Object value) {
    return '${value}min';
  }

  @override
  String roomInfoScreenTtlHours(Object value) {
    return '${value}h';
  }

  @override
  String get roomInfoScreenPasswordLabel => 'MOT DE PASSE';

  @override
  String get roomInfoScreenLockedBadge => 'VERROUILLÉ';

  @override
  String get roomInfoScreenNoneBadge => 'AUCUN';

  @override
  String get roomInfoScreenPasswordProtectedNote =>
      'ce salon est protégé. par sécurité, le mot de passe actuel n\'est pas affiché, entres-en un nouveau pour le remplacer.';

  @override
  String get roomInfoScreenReplacePasswordHint => 'Remplacer le mot de passe';

  @override
  String get roomInfoScreenSetPasswordHint =>
      'Verrouiller avec un mot de passe';

  @override
  String get roomInfoScreenRemovePasswordButton => 'SUPPRIMER LE MOT DE PASSE';

  @override
  String get roomInfoScreenSharedContentLabel => 'CONTENU PARTAGÉ';

  @override
  String roomInfoScreenMembersLabel(Object count) {
    return 'MEMBRES · $count';
  }

  @override
  String get roomInfoScreenLeavingButton => 'DÉPART…';

  @override
  String get roomInfoScreenLeaveRoomButton => 'QUITTER LE SALON';

  @override
  String get roomInfoScreenDeletingButton => 'SUPPRESSION…';

  @override
  String get roomInfoScreenDeleteButtonLabel => 'SUPPRIMER';

  @override
  String get roomInfoScreenEndingConversationButton => 'FIN EN COURS…';

  @override
  String get roomInfoScreenEndConversationButton =>
      'METTRE FIN À LA CONVERSATION';

  @override
  String get roomInfoScreenHeaderConversation => 'CONVERSATION';

  @override
  String get roomInfoScreenHeaderRoomSettings => 'PARAMÈTRES DU SALON';

  @override
  String get roomInfoScreenViewProfilePictureSemantic =>
      'Voir la photo de profil';

  @override
  String get roomInfoScreenViewRoomPictureSemantic => 'Voir la photo du salon';

  @override
  String get roomInfoScreenChangeRoomPictureSemantic =>
      'Changer la photo du salon';

  @override
  String get roomInfoScreenAddRoomPictureSemantic =>
      'Ajouter une photo au salon';

  @override
  String get roomInfoScreenOwnerBadge => 'PROPRIÉTAIRE';

  @override
  String get roomInfoScreenNoneCount => 'aucun';

  @override
  String get cameraScreenAccessDeniedMessage =>
      'L\'accès à la caméra est désactivé.\nActive-le dans Réglages pour prendre une photo.';

  @override
  String get cameraScreenOpeningSystemCamera =>
      'Ouverture de l\'appareil photo du système…';

  @override
  String get cameraScreenCloseButtonLabel => 'Fermer l\'appareil photo';

  @override
  String get cameraScreenLowLightBoostOnLabel =>
      'Boost en basse lumière : activé';

  @override
  String get cameraScreenLowLightBoostOffLabel =>
      'Boost en basse lumière : désactivé';

  @override
  String cameraScreenFlashStatusLabel(Object mode) {
    return 'Flash : $mode';
  }

  @override
  String get cameraScreenChooseFromLibraryLabel => 'Choisir dans la galerie';

  @override
  String get cameraScreenSwitchCameraLabel => 'Changer de caméra';

  @override
  String get cameraScreenTakePhotoLabel => 'Prendre une photo';

  @override
  String get childPolicyScreenAddByUsernameLabel =>
      'Ajouter par nom d’utilisateur';

  @override
  String get childPolicyScreenAddCta => 'Ajouter';

  @override
  String childPolicyScreenAddGuardianBlurb(Object name) {
    return 'Cette personne obtient exactement les mêmes droits que toi : chaque demande à approuver, chaque réglage à modifier, et le pouvoir de te retirer. $name la considère aussitôt comme de la famille.';
  }

  @override
  String get childPolicyScreenAddGuardianHeading =>
      'Ajouter une grande personne';

  @override
  String get childPolicyScreenAddGuardianHint => 'Son nom d’utilisateur';

  @override
  String get childPolicyScreenAllowCta => 'Autoriser';

  @override
  String childPolicyScreenAllowSomeoneBlurb(Object childName) {
    return 'On ne te redemandera plus rien à ce sujet, que $childName ajoute cette personne, ou que cette personne ajoute $childName.';
  }

  @override
  String get childPolicyScreenAllowSomeoneHeading => 'Autoriser quelqu’un';

  @override
  String get childPolicyScreenAskToAddLabel => 'Demander à ajouter';

  @override
  String get childPolicyScreenAskToAddOffDesc =>
      'Famille uniquement, pas de nouvelles demandes';

  @override
  String get childPolicyScreenAskToAddOnDesc =>
      'Peut te demander la permission pour de nouvelles personnes';

  @override
  String get childPolicyScreenBothFinalNote =>
      'Ces deux actions sont définitives. Pour te retirer à la place, c’est dans Grandes personnes, plus haut.';

  @override
  String get childPolicyScreenCallsLabel => 'Appels';

  @override
  String get childPolicyScreenCallsOffDesc => 'Messages uniquement';

  @override
  String get childPolicyScreenCallsOnDesc =>
      'Voix + vidéo avec les personnes autorisées';

  @override
  String get childPolicyScreenCancelLabel => 'Annuler';

  @override
  String get childPolicyScreenCancelSemanticLabel => 'Annuler';

  @override
  String get childPolicyScreenContactAddedRequestSent =>
      'Ajouté. La demande est en route';

  @override
  String get childPolicyScreenContactAddedToList =>
      'Ajouté à la liste des autorisés';

  @override
  String get childPolicyScreenCreateRoomsLabel => 'Créer des salons';

  @override
  String get childPolicyScreenCreateRoomsOffDesc =>
      'Ne peut pas créer de salons';

  @override
  String get childPolicyScreenCreateRoomsOnDesc =>
      'Peut créer ses propres salons privés';

  @override
  String get childPolicyScreenDeleteAccountBody =>
      'Tout disparaît : ses messages, ses photos, ses salons et ses amis. C’est irréversible, et le nom d’utilisateur est libéré pour quelqu’un d’autre.';

  @override
  String get childPolicyScreenDeleteAccountFailed =>
      'Impossible de supprimer le compte. Réessaie';

  @override
  String childPolicyScreenDeleteAccountHeadline(Object name) {
    return 'Supprimer le compte de $name ?';
  }

  @override
  String get childPolicyScreenDeleteDangerDetail =>
      'Messages, photos, salons et amis, tout disparaît. Irréversible.';

  @override
  String childPolicyScreenDeleteDangerLabel(Object name) {
    return 'Supprimer le compte de $name';
  }

  @override
  String get childPolicyScreenDeleteForeverCta => 'Supprimer pour toujours';

  @override
  String get childPolicyScreenErrorAddContactGeneric =>
      'Impossible de l’ajouter. Réessaie';

  @override
  String get childPolicyScreenErrorCannotAddSelf =>
      'C’est son propre nom d’utilisateur';

  @override
  String get childPolicyScreenErrorChildNotAllowed =>
      'Un enfant ne peut pas être une grande personne';

  @override
  String get childPolicyScreenErrorGenericGuardian =>
      'Ça n’a pas marché. Réessaie';

  @override
  String get childPolicyScreenErrorLastGuardian =>
      'Quelqu’un doit s’occuper de lui. Ajoute d’abord une autre grande personne';

  @override
  String get childPolicyScreenErrorNotYours =>
      'Ce n’est pas à toi de changer ça';

  @override
  String get childPolicyScreenErrorUserNotFound =>
      'Aucun compte avec ce pseudo';

  @override
  String get childPolicyScreenGraduateBlurb =>
      'Il devient un compte normal avec ce mot de passe, et chaque grande personne perd toute visibilité. Impossible de revenir en arrière : il devrait être réinvité comme n’importe qui d’autre.';

  @override
  String get childPolicyScreenGraduateCta => 'Diplômer';

  @override
  String get childPolicyScreenGraduateDangerDetail =>
      'Il garde tout et reçoit un mot de passe. Tu perds toute visibilité. Irréversible.';

  @override
  String get childPolicyScreenGraduateDangerLabel =>
      'Passer à un compte complet';

  @override
  String get childPolicyScreenGraduateFailed =>
      'Impossible de le diplômer. Réessaie';

  @override
  String childPolicyScreenGraduateHeading(Object name) {
    return 'Diplômer $name';
  }

  @override
  String get childPolicyScreenGraduateHint => 'Un mot de passe pour lui';

  @override
  String get childPolicyScreenGrantsFooterNote =>
      'Retirer un salon les en fait sortir aussi. Retirer une personne supprime aussi leur conversation, pour les deux.';

  @override
  String get childPolicyScreenGrownUpsDesc =>
      'Tout le monde ici peut approuver, changer les réglages et tout voir. N’importe lequel peut agir seul, rien n’attend les autres.';

  @override
  String get childPolicyScreenGuardianAdded =>
      'Ajouté. Il peut s’occuper de lui maintenant';

  @override
  String childPolicyScreenGuardianRemoved(Object name) {
    return '$name retiré';
  }

  @override
  String childPolicyScreenGuardianYouSuffix(Object name) {
    return '$name (toi)';
  }

  @override
  String get childPolicyScreenLoading => 'Chargement…';

  @override
  String get childPolicyScreenLockedLabel => 'Verrouillé';

  @override
  String get childPolicyScreenMediaLabel => 'Photos + voix';

  @override
  String get childPolicyScreenMediaOffDesc => 'Texte seulement';

  @override
  String get childPolicyScreenMediaOnDesc =>
      'Il peut envoyer des photos, vidéos et notes vocales';

  @override
  String get childPolicyScreenNoRoomsYet => 'Pas encore de salon';

  @override
  String get childPolicyScreenPeopleAllowedDesc =>
      'N’importe qui ici peut être ajouté sans qu’on te redemande, peu importe qui commence.';

  @override
  String get childPolicyScreenPublicRoomsBody =>
      'Toujours désactivé pour les enfants. Découvrir (la liste des salons appartenant à des gens que tu ne connais pas) est complètement masqué et ne peut pas être activé. Les salons auxquels quelqu’un les invite continuent de fonctionner normalement.';

  @override
  String get childPolicyScreenPublicRoomsLabel => 'Salons publics';

  @override
  String childPolicyScreenRemoveGuardianBody(Object child, Object guardian) {
    return '$guardian ne verra plus ni n’approuvera plus rien pour $child.';
  }

  @override
  String childPolicyScreenRemoveGuardianHeadline(Object name) {
    return 'Retirer $name ?';
  }

  @override
  String get childPolicyScreenRemoveLabel => 'Retirer';

  @override
  String childPolicyScreenRoomMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count membres',
      one: '$count membre',
    );
    return '$_temp0';
  }

  @override
  String get childPolicyScreenSectionGrownUps => 'Grandes personnes';

  @override
  String get childPolicyScreenSectionPeopleAllowed => 'Personnes autorisées';

  @override
  String get childPolicyScreenSectionRoomsAllowed => 'Salons autorisés';

  @override
  String get childPolicyScreenSectionWhatTheyCanDo => 'Ce qu’il peut faire';

  @override
  String get childPolicyScreenSectionWhenDone => 'Quand c’est terminé';

  @override
  String get childPolicyScreenSendNowOffDesc =>
      'Rien ne se passe tant que l’un des deux n’ajoute pas l’autre';

  @override
  String get childPolicyScreenSendNowOnDesc =>
      'La personne reçoit ta demande tout de suite';

  @override
  String get childPolicyScreenSendRequestNowLabel =>
      'Envoyer la demande maintenant';

  @override
  String childPolicyScreenSoleGuardianNote(Object name) {
    return 'Tu es la seule grande personne de $name, alors tu ne peux pas juste partir. Ajoute quelqu’un d’autre d’abord, ou utilise l’une de ces options.';
  }

  @override
  String get childPolicyScreenStepAwayLabel => 'Se retirer';

  @override
  String childPolicyScreenStopSupervisingBody(Object name) {
    return 'Tu perdras toute visibilité sur le compte de $name : ses demandes, ses contacts, ses salons. Les autres grandes personnes continuent de veiller sur $name.';
  }

  @override
  String get childPolicyScreenStopSupervisingCta => 'Arrêter de superviser';

  @override
  String get childPolicyScreenStopSupervisingHeadline =>
      'Arrêter de superviser ?';

  @override
  String get childPolicyScreenTakeBackFailed =>
      'Impossible de les reprendre. Réessaie';

  @override
  String get childPolicyScreenTakeBackLabel => 'Reprendre';

  @override
  String get childPolicyScreenUsernameHint => 'Nom d’utilisateur';

  @override
  String get childPolicyScreenYou => 'Toi';

  @override
  String get roomContentScreenDefaultDocumentName => 'Document';

  @override
  String get roomContentScreenCouldntOpenFile =>
      'Impossible d’ouvrir ce fichier';

  @override
  String get roomContentScreenCouldntShare => 'Impossible de les partager';

  @override
  String roomContentScreenLinksCopied(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count liens copiés',
      one: 'Copié',
    );
    return '$_temp0';
  }

  @override
  String roomContentScreenDeleteHeadline(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer $count messages',
      one: 'Supprimer le message',
    );
    return '$_temp0';
  }

  @override
  String get roomContentScreenDeleteBody =>
      'Ça les supprime pour tout le monde dans ce salon. C’est irréversible.';

  @override
  String get roomContentScreenDeleteForEveryone =>
      'Supprimer pour tout le monde';

  @override
  String get roomContentScreenCancelTooltip => 'Annuler';

  @override
  String get roomContentScreenBackTooltip => 'Retour';

  @override
  String get roomContentScreenSelectingLabel => 'Sélection';

  @override
  String get roomContentScreenSharedContentLabel => 'Contenu partagé';

  @override
  String roomContentScreenSelectionCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sélectionnés',
      one: '$count sélectionné',
      zero: 'Rien de sélectionné',
    );
    return '$_temp0';
  }

  @override
  String get roomContentScreenSelectAllLabel => 'Sélectionner';

  @override
  String get roomContentScreenSelectAllActiveLabel => 'Tout';

  @override
  String get roomContentScreenEmptyMedia => 'Pas encore de photos ni de vidéos';

  @override
  String get roomContentScreenEmptyFiles => 'Pas encore de fichiers';

  @override
  String get roomContentScreenEmptyVoice => 'Pas encore de notes vocales';

  @override
  String get roomContentScreenEmptyLinks => 'Pas encore de liens';

  @override
  String get roomContentScreenEmptySaved =>
      'Rien d’enregistré pour l’instant. Appuie longuement sur un message et choisis Enregistrer.\n\nCe que tu gardes ici n’appartient qu’à toi. Un message épinglé, lui, est vu par toute la salle.';

  @override
  String get roomContentScreenLoadFailed => 'Impossible de charger ça';

  @override
  String roomContentScreenVoiceMessageFrom(Object name) {
    return 'Message vocal de $name';
  }

  @override
  String get roomContentScreenForwardAction => 'Transférer';

  @override
  String get roomContentScreenCopyAction => 'Copier';

  @override
  String get roomContentScreenSaveAction => 'Enregistrer';

  @override
  String get roomContentScreenShareAction => 'Partager';

  @override
  String get roomContentScreenInChatAction => 'Dans le chat';

  @override
  String get roomContentScreenDeleteAction => 'Supprimer';

  @override
  String get messageActionMenuReplyLabel => 'Répondre';

  @override
  String get messageActionMenuEditLabel => 'Modifier';

  @override
  String get messageStampEditedLabel => 'modifié';

  @override
  String get composerEditCardTitle => 'Modifier le message';

  @override
  String get spoilerRevealHint =>
      'Spoiler. Activer pour révéler le texte masqué';

  @override
  String get formatToolbarFormatLabel => 'Format';

  @override
  String get formatToolbarBoldLabel => 'Gras';

  @override
  String get formatToolbarItalicLabel => 'Italique';

  @override
  String get formatToolbarStrikethroughLabel => 'Barré';

  @override
  String get formatToolbarUnderlineLabel => 'Souligné';

  @override
  String get formatToolbarSpoilerLabel => 'Spoiler';

  @override
  String get formatToolbarLinkLabel => 'Lien';

  @override
  String get formatToolbarCodeLabel => 'Code';

  @override
  String get linkInputSheetTitle => 'LIEN';

  @override
  String get linkInputSheetHint => 'https://example.com';

  @override
  String get linkInputSheetApplyLabel => 'APPLIQUER LE LIEN';

  @override
  String get linkInputSheetApplySub =>
      'Le texte sélectionné ouvrira cette adresse quand on le touche';

  @override
  String get linkInputSheetRemoveLabel => 'RETIRER LE LIEN';

  @override
  String get linkConfirmSheetTitle => 'Ouvrir ce lien ?';

  @override
  String get linkConfirmSheetOpenLabel => 'Ouvrir le lien';

  @override
  String get linkConfirmSheetCancelLabel => 'Annuler';

  @override
  String get roomScreenEditExpiredSnack =>
      'Trop tard pour modifier. Les messages ne peuvent être modifiés que pendant 15 minutes.';

  @override
  String get roomScreenEditFailedSnack =>
      'Impossible d\'enregistrer la modification. Vérifie ta connexion et réessaie.';

  @override
  String get messageActionMenuForwardLabel => 'Transférer';

  @override
  String get messageActionMenuViewThreadLabel => 'Voir le fil';

  @override
  String get messageActionMenuCopyLabel => 'Copier';

  @override
  String get messageActionMenuCopyNameLabel => 'Copier le nom';

  @override
  String get messageActionMenuCopyCoordinatesLabel => 'Copier les coordonnées';

  @override
  String get messageActionMenuPinLabel => 'Épingler';

  @override
  String get messageActionMenuUnpinLabel => 'Désépingler';

  @override
  String get messageActionMenuSelectLabel => 'Sélectionner';

  @override
  String get messageActionMenuProfileLabel => 'Profil';

  @override
  String get messageActionMenuDeleteLabel => 'Supprimer';

  @override
  String get messageActionMenuReportLabel => 'Signaler';

  @override
  String get themeScreenTitle => 'thème.';

  @override
  String get themeScreenTapToApplyHint =>
      'appuie pour appliquer · ⛶ pour l\'aperçu complet';

  @override
  String get themeScreenFamilyBasicName => 'BASIQUE';

  @override
  String get themeScreenFamilyBasicTagline => 'inspiré d\'iOS · 5 palettes';

  @override
  String get themeScreenFamilyVaultName => 'COFFRE';

  @override
  String get themeScreenFamilyVaultTagline =>
      'dossier confidentiel · noir + ivoire';

  @override
  String get themeScreenFamilyOthersName => 'AUTRES';

  @override
  String get themeScreenFamilyOthersTagline => 'ambiances singulières';

  @override
  String get themeScreenActiveBadge => 'ACTIF';

  @override
  String get themeScreenTapToApplyLabel => 'appuie pour appliquer';

  @override
  String themeScreenCarouselActiveLabel(Object name) {
    return 'ACTIF : $name';
  }

  @override
  String themeScreenCarouselApplyLabel(Object name) {
    return 'APPLIQUER $name';
  }

  @override
  String get themeScreenPreviewGreeting => 'hey, toi.';

  @override
  String get themeScreenPreviewSectionLabel => 'CONVERSATION';

  @override
  String get themeScreenPreviewRoomOneName => 'club design';

  @override
  String get themeScreenPreviewRoomOneSub => 'mia : a livré la nouvelle tuile.';

  @override
  String get themeScreenPreviewRoomTwoName => 'chambre · ☾';

  @override
  String get themeScreenPreviewRoomTwoSub => 'scellé dans 4h.';

  @override
  String get themeScreenPreviewBubbleQuestion => 'ça donne quoi ?';

  @override
  String get themeScreenPreviewBubbleAnswer => 'on dirait le bon.';

  @override
  String get callScreenVideoCallLabel => 'Appel vidéo';

  @override
  String get callScreenVoiceCallLabel => 'Appel vocal';

  @override
  String callScreenStatusCalling(String kind) {
    return '$kind · appel…';
  }

  @override
  String callScreenStatusRinging(Object kind) {
    return '$kind · sonnerie…';
  }

  @override
  String callScreenStatusIncoming(Object kind) {
    return '$kind · entrant';
  }

  @override
  String callScreenStatusConnecting(Object kind) {
    return '$kind · connexion…';
  }

  @override
  String get callScreenStatusConnected => 'Connecté';

  @override
  String get callScreenStatusEnded => 'Appel terminé';

  @override
  String get callScreenStatusFailed => 'Échec de l\'appel';

  @override
  String get callScreenStatusSwitching => 'Changement d\'appareil…';

  @override
  String get callScreenStatusMoved => 'Déplacé';

  @override
  String get callScreenStatusReconnecting => 'Reconnexion…';

  @override
  String get callScreenPoorConnectionLabel => 'Mauvaise connexion';

  @override
  String get callScreenWeakConnectionLabel => 'Connexion faible';

  @override
  String get callScreenControlUnmute => 'Activer le micro';

  @override
  String get callScreenControlMute => 'Couper le micro';

  @override
  String get callScreenControlCamOn => 'Activer la caméra';

  @override
  String get callScreenControlCamOff => 'Couper la caméra';

  @override
  String get callScreenPeerCameraOff => 'Caméra désactivée';

  @override
  String get callScreenPeerCameraPaused => 'Caméra en pause';

  @override
  String get callScreenControlFlip => 'Basculer';

  @override
  String get callScreenControlSpeaker => 'Haut-parleur';

  @override
  String get callAudioControlLabel => 'Audio';

  @override
  String get callAudioSheetTitle => 'Audio';

  @override
  String get callAudioRoutePhone => 'Téléphone';

  @override
  String get callAudioRouteHeadphones => 'Écouteurs';

  @override
  String get callAudioRouteBluetooth => 'Bluetooth';

  @override
  String get callAudioRouteCar => 'Voiture';

  @override
  String get callAudioRouteOther => 'Autre appareil';

  @override
  String get callAudioMicFollowsNote =>
      'Le micro suit l\'appareil que tu choisis.';

  @override
  String get callAudioMicrophoneHeader => 'Micro';

  @override
  String get callAudioUnknownDevice => 'Appareil inconnu';

  @override
  String get callAudioNoDevices => 'Aucun appareil trouvé';

  @override
  String get callAudioSwitchFailed => 'Impossible de changer d\'appareil audio';

  @override
  String get callScreenControlEnd => 'Raccrocher';

  @override
  String get linkPreviewCardLinkLabel => 'Lien';

  @override
  String friendRequestDraftScreenAcceptedSnackbar(Object name) {
    return '$name a accepté ta demande';
  }

  @override
  String get friendRequestDraftScreenWithdrawnSnackbar =>
      'Cette demande a été retirée';

  @override
  String get friendRequestDraftScreenDeclinedSnackbar => 'Demande refusée';

  @override
  String get friendRequestDraftScreenErrorBlocked =>
      'Tu as bloqué cette personne. Débloque-la d\'abord.';

  @override
  String get friendRequestDraftScreenErrorNotAccepting =>
      'Cette personne n\'accepte pas de demandes d\'ami en ce moment.';

  @override
  String get friendRequestDraftScreenErrorSendFailed =>
      'Impossible d\'envoyer. Réessaie.';

  @override
  String get friendRequestDraftScreenIncomingRequestLabel => 'Demande reçue';

  @override
  String get friendRequestDraftScreenNewRequestLabel => 'Nouvelle demande';

  @override
  String friendRequestDraftScreenIntroIncoming(Object name) {
    return '$name veut démarrer une conversation.';
  }

  @override
  String get friendRequestDraftScreenIntroOutgoing =>
      'envoie quelques lignes. cette personne peut accepter ou refuser.';

  @override
  String get friendRequestDraftScreenIntroFooter =>
      'Rien ici ne reste nulle part tant que les deux personnes ne sont pas d\'accord.';

  @override
  String get friendRequestDraftScreenRoomTypeLabel => 'Type de salon';

  @override
  String get friendRequestDraftScreenRoomTypeEphemeral => 'Éphémère';

  @override
  String get friendRequestDraftScreenRoomTypeStandard => 'Standard';

  @override
  String get friendRequestDraftScreenLifetimeLabel => 'Durée';

  @override
  String friendRequestDraftScreenDurationSeconds(Object seconds) {
    return '${seconds}s';
  }

  @override
  String friendRequestDraftScreenDurationMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String friendRequestDraftScreenDurationHours(Object hours) {
    return '$hours h';
  }

  @override
  String get friendRequestDraftScreenHintWhisperOptional =>
      'Chuchote une première ligne · facultatif';

  @override
  String get friendRequestDraftScreenHintFirstMessageOptional =>
      'Ajoute un premier message · facultatif';

  @override
  String get friendRequestDraftScreenHintWhisperFades =>
      'Chuchote · s\'efface automatiquement';

  @override
  String get friendRequestDraftScreenHintStartWith => 'De quoi commencer';

  @override
  String get friendRequestDraftScreenApproveButton =>
      'Accepter et ouvrir le salon';

  @override
  String get friendRequestDraftScreenDeclineButton => 'Refuser';

  @override
  String get friendRequestDraftScreenCancelRequestButton =>
      'Annuler la demande';

  @override
  String get friendRequestDraftScreenAskGrownUpButton =>
      'Demande à une grande personne';

  @override
  String get friendRequestDraftScreenSendRequestButton => 'Envoyer la demande';

  @override
  String get discoverScreenTitle => 'découvre.';

  @override
  String get discoverScreenCaptionPeople => 'gens';

  @override
  String get discoverScreenCaptionRooms => 'salons';

  @override
  String get discoverScreenCaptionRequests => 'demandes';

  @override
  String get discoverScreenPeopleBandLabel => 'Gens';

  @override
  String get discoverScreenRoomsBandLabel => 'Salons';

  @override
  String get discoverScreenFindPeopleTitle => 'Trouver des gens';

  @override
  String get discoverScreenFindPeopleSubtitleChild =>
      'Tape un nom d\'utilisateur complet';

  @override
  String get discoverScreenFindPeopleSubtitleAdult =>
      'Cherche par @pseudo ou par nom';

  @override
  String get discoverScreenRequestsSectionLabel => 'Demandes';

  @override
  String get discoverScreenInboxQuiet => 'Boîte tranquille';

  @override
  String get discoverScreenNothingPending => 'Rien d\'envoyé';

  @override
  String get discoverScreenYourPeopleLabel => 'Amis';

  @override
  String get discoverScreenNoFriendsYetWithHint =>
      'Personne pour l\'instant. Trouve des gens plus haut';

  @override
  String get discoverScreenNoFriendsYet => 'Personne pour l\'instant';

  @override
  String get discoverScreenSearchRoomsTitle => 'Chercher des salons';

  @override
  String get discoverScreenSearchRoomsSubtitle =>
      'Trouve un salon public par son nom';

  @override
  String get discoverScreenYourRoomsLabel => 'Salons';

  @override
  String get discoverScreenNoRoomsYet => 'Aucun salon pour l\'instant';

  @override
  String get discoverScreenIncomingLabel => 'Reçues';

  @override
  String get discoverScreenOutgoingLabel => 'Envoyées';

  @override
  String get discoverScreenIncomingLabelCaps => 'REÇUES';

  @override
  String get discoverScreenOutgoingLabelCaps => 'ENVOYÉES';

  @override
  String get discoverScreenJumpPeopleLabel => 'Personnes';

  @override
  String get discoverScreenJumpRoomsLabel => 'Salons';

  @override
  String discoverScreenJumpToSemanticLabel(Object label) {
    return 'Aller à $label';
  }

  @override
  String get imageCropScreenDefaultTitle => 'Ajuster';

  @override
  String get imageCropScreenDefaultConfirmLabel => 'Utiliser la photo';

  @override
  String get imageCropScreenSavingButton => 'Enregistrement…';

  @override
  String get imageCropScreenCancelButton => 'Annuler';

  @override
  String get imageCropScreenHeicUnsupported =>
      'Ce navigateur ne peut pas ouvrir les photos HEIC';

  @override
  String get imageCropScreenLoadFailed => 'Impossible d’ouvrir cette image';

  @override
  String get imageCropScreenHintCircle =>
      'Glisse pour déplacer, pince pour zoomer';

  @override
  String get imageCropScreenHintRect => 'Glisse et pince pour cadrer';

  @override
  String get loginScreenSignInHeroMuted => 'content de\n';

  @override
  String get loginScreenSignInHeroInk => 'te revoir.';

  @override
  String get loginScreenSignInFirstHeroMuted => 'bonjour\n';

  @override
  String get loginScreenSignInFirstHeroInk => 'à toi.';

  @override
  String get loginScreenSignInCta => 'SE CONNECTER';

  @override
  String get loginScreenSignUpHeroMuted => 'nouveau\n';

  @override
  String get loginScreenSignUpHeroInk => 'membre.';

  @override
  String get loginScreenSignUpCta => 'OUVRIR UN COMPTE';

  @override
  String get loginScreenResetHeroMuted => 'réinitialise\n';

  @override
  String get loginScreenResetHeroInk => 'ton mot de passe.';

  @override
  String get loginScreenResetCta => 'RÉINITIALISER LE MOT DE PASSE';

  @override
  String get loginScreenErrorPasswordsDontMatch =>
      'Les mots de passe ne correspondent pas.';

  @override
  String get loginScreenErrorChoosePasswordFirst =>
      'Choisis d’abord un mot de passe.';

  @override
  String get loginScreenUsernameHint => 'nom d’utilisateur';

  @override
  String get loginScreenPasswordHint => 'mot de passe';

  @override
  String get loginScreenConfirmPasswordHint => 'confirmer le mot de passe';

  @override
  String get loginScreenNameOptionalHint => 'nom (facultatif)';

  @override
  String get loginScreenRecoveryPhraseHint =>
      'ta phrase de récupération de 12 mots';

  @override
  String get loginScreenNewPasswordHint => 'nouveau mot de passe';

  @override
  String get loginScreenBackToSignIn => '← retour à la connexion';

  @override
  String get loginScreenForgotPassword => 'mot de passe oublié ?';

  @override
  String get loginScreenSettingUpKidsPhone => 'configurer un compte enfant';

  @override
  String get loginScreenLegalPrefix => 'En ouvrant un compte, tu acceptes les ';

  @override
  String get loginScreenLegalTermsLink => 'Conditions d’utilisation';

  @override
  String get loginScreenLegalMiddle => ' et la ';

  @override
  String get loginScreenLegalPrivacyLink => 'Politique de confidentialité';

  @override
  String get loginScreenLegalSuffix => '.';

  @override
  String get loginScreenAlreadyHerePrompt => 't\'es déjà là ? ';

  @override
  String get loginScreenSignInLink => 'se connecter';

  @override
  String get loginScreenNoAccountPrompt => 'pas de compte ? ';

  @override
  String get loginScreenOpenOneLink => 'en ouvrir un';

  @override
  String loginScreenWordCounter(Object count) {
    return '$count/12 mots';
  }

  @override
  String get homeShellEmptyRoomHint =>
      'choisis un salon pour commencer à discuter';

  @override
  String get homeShellEmptySettingHint => 'choisis un paramètre';

  @override
  String get searchScreenHintPeople => 'Rechercher des personnes';

  @override
  String get searchScreenHintRooms => 'Rechercher des salons publics';

  @override
  String get searchScreenPeoplePromptChild =>
      'Tape un pseudo complet pour trouver quelqu\'un de nouveau';

  @override
  String get searchScreenPeoplePromptDefault =>
      'recherche par pseudo ou par nom';

  @override
  String get searchScreenNoMatchChild =>
      'Personne ne correspond. Pour une nouvelle personne,\nil faut son pseudo complet, à la lettre près';

  @override
  String get searchScreenNoMatchDefault => 'Personne ne correspond';

  @override
  String get searchScreenNoRoomsYet => 'Pas encore de salon public';

  @override
  String get searchScreenNoRoomsMatch => 'Aucun salon public ne correspond';

  @override
  String get searchScreenActionAskToAdd => 'Demander l\'ajout';

  @override
  String get searchScreenActionSendRequest => 'Envoyer une demande';

  @override
  String get searchScreenActionCancel => 'Annuler';

  @override
  String get searchScreenActionApprove => 'Approuver';

  @override
  String get searchScreenActionOpenDm => 'Ouvrir le DM';

  @override
  String get searchScreenAskedLabel => 'demandé';

  @override
  String get profileVisibilityScreenTitle => 'préférences de visibilité.';

  @override
  String get profileVisibilityScreenSubtitle =>
      'contrôle ce que les autres voient, et comment ils peuvent te contacter.';

  @override
  String get profileVisibilityScreenSectionProfile => 'PROFIL';

  @override
  String get profileVisibilityScreenAvatarLabel => 'AVATAR';

  @override
  String get profileVisibilityScreenAvatarDesc => 'ta photo de profil';

  @override
  String get profileVisibilityScreenOnlineAwayLabel => 'EN LIGNE / ABSENT';

  @override
  String get profileVisibilityScreenOnlineAwayDesc =>
      'si tu apparais actif en ce moment';

  @override
  String get profileVisibilityScreenLastSeenLabel => 'DERNIÈRE CONNEXION';

  @override
  String get profileVisibilityScreenLastSeenDesc =>
      'la dernière fois que tu étais dans le coin';

  @override
  String get profileVisibilityScreenSectionMessages => 'MESSAGES';

  @override
  String get profileVisibilityScreenSendReadReceiptsLabel =>
      'ENVOYER LES ACCUSÉS DE LECTURE';

  @override
  String get profileVisibilityScreenSendReadReceiptsDesc =>
      'activé, les autres peuvent voir que tu as lu leurs messages';

  @override
  String get profileVisibilityScreenShowReadReceiptsLabel =>
      'AFFICHER LES ACCUSÉS DE LECTURE';

  @override
  String get profileVisibilityScreenShowReadReceiptsDesc =>
      'voir la mention « VU » sur tes propres messages une fois lus';

  @override
  String get profileVisibilityScreenShowReadReceiptsHint =>
      'seuls les lecteurs ayant activé ENVOYER LES ACCUSÉS DE LECTURE y contribuent. les autres restent invisibles.';

  @override
  String get profileVisibilityScreenSectionPeople => 'PERSONNES';

  @override
  String get profileVisibilityScreenFriendRequestsLabel => 'DEMANDES D\'AMI';

  @override
  String get profileVisibilityScreenFriendRequestsDesc =>
      'qui peut t\'envoyer des demandes d\'ami';

  @override
  String get profileVisibilityScreenSupervisedTitle =>
      'TES GRANDES PERSONNES RÈGLENT ÇA';

  @override
  String get profileVisibilityScreenSupervisedBody =>
      'Tu peux voir ici tout ce que voient les autres, mais seule une grande personne peut le changer. Elle peut toujours voir ta photo, quand tu es en ligne et la dernière fois que tu étais là.';

  @override
  String get profileVisibilityScreenOptionPublic => 'PUBLIC';

  @override
  String get profileVisibilityScreenOptionFriends => 'AMIS';

  @override
  String get profileVisibilityScreenOptionNobody => 'PERSONNE';

  @override
  String get profileVisibilityScreenOptionOn => 'ACTIVÉ';

  @override
  String get profileVisibilityScreenOptionOff => 'DÉSACTIVÉ';

  @override
  String get profileVisibilityScreenOptionAnyone => 'TOUT LE MONDE';

  @override
  String get logoScreenTitle => 'logo de l\'appli.';

  @override
  String get logoScreenSubtitle =>
      'le symbole dans ton en-tête, à toi de voir.';

  @override
  String get logoScreenAutoLabel => 'AUTO';

  @override
  String get logoScreenAutoDescription =>
      'suit ton thème. le symbole change avec la palette.';

  @override
  String get logoScreenManualLabel => 'MANUEL';

  @override
  String get logoScreenManualDescription =>
      'choisis n\'importe quel symbole, garde ton thème.';

  @override
  String get logoScreenAlwaysDefaultLabel => 'TOUJOURS PAR DÉFAUT';

  @override
  String get logoScreenAlwaysDefaultDescription =>
      'le symbole MonkeyHub, quel que soit le thème.';

  @override
  String get logoScreenActiveBadge => 'ACTIF';

  @override
  String get logoScreenMonkeyCollectionHeader => 'COLLECTION DE SINGES';

  @override
  String get logoScreenThemesHeader => 'THÈMES';

  @override
  String get recoveryPhraseScreenCopiedSnackbar =>
      'Copié. Colle-le dans un endroit sûr';

  @override
  String get recoveryPhraseScreenConfirmHeroMuted => 'Confirme\n';

  @override
  String get recoveryPhraseScreenConfirmHeroInk => 'que c\'est toi.';

  @override
  String get recoveryPhraseScreenPasswordBody =>
      'Ton mot de passe, pour que personne d\'autre ne puisse ajouter une phrase de récupération à ton compte.';

  @override
  String get recoveryPhraseScreenPasswordHint => 'Mot de passe';

  @override
  String get recoveryPhraseScreenContinueButton => 'CONTINUER';

  @override
  String get recoveryPhraseScreenNotNowLink => 'pas maintenant';

  @override
  String get recoveryPhraseScreenEnterPasswordError =>
      'Entre ton mot de passe.';

  @override
  String get recoveryPhraseScreenSaveHeroMuted => 'Sauvegarde\n';

  @override
  String get recoveryPhraseScreenSaveHeroInk => 'ces mots.';

  @override
  String get recoveryPhraseScreenWordsBody =>
      'Ces douze mots sont ton seul moyen de retrouver l\'accès à ton compte si tu oublies ton mot de passe. On ne peut pas te les remontrer, et on ne peut pas les récupérer à ta place.';

  @override
  String get recoveryPhraseScreenCopyButton => 'COPIER';

  @override
  String get recoveryPhraseScreenPaperHint =>
      'Si tu peux, note-les sur papier. Tout ce qui est sur ce téléphone peut se perdre avec lui.';

  @override
  String get recoveryPhraseScreenSavedButton => 'JE LES AI SAUVEGARDÉS';

  @override
  String get recoveryPhraseScreenBackLink => '← retour';

  @override
  String get recoveryPhraseScreenKeepPhraseLink =>
      'pas maintenant, garder ma phrase actuelle';

  @override
  String get homeScreenProfileSemanticLabel => 'Ton profil';

  @override
  String homeScreenGreeting(Object name) {
    return 'salut, $name.';
  }

  @override
  String get homeScreenNewRoomSemanticLabel => 'Nouveau salon';

  @override
  String get homeScreenEmptyRoomsMessage => 'Pas encore de salon. Crées-en un';

  @override
  String get groupCallScreenTitleVideo => 'Appel vidéo de groupe';

  @override
  String get groupCallScreenTitleVoice => 'Appel vocal de groupe';

  @override
  String groupCallScreenParticipantCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count dans l’appel',
      one: 'Juste toi',
    );
    return '$_temp0';
  }

  @override
  String get groupCallScreenReconnecting => 'Reconnexion…';

  @override
  String get groupCallScreenUnmuteLabel => 'Activer micro';

  @override
  String get groupCallScreenMuteLabel => 'Couper micro';

  @override
  String get groupCallScreenCamOnLabel => 'Activer la caméra';

  @override
  String get groupCallScreenCamOffLabel => 'Couper la caméra';

  @override
  String get groupCallScreenFlipLabel => 'Retourner';

  @override
  String get groupCallScreenSpeakerLabel => 'Haut-parleur';

  @override
  String get groupCallScreenLeaveLabel => 'Quitter';

  @override
  String get groupCallScreenYouLabel => 'Toi';

  @override
  String roomFilterDrawerButtonActiveSemanticLabel(Object summary) {
    return 'Filtré par $summary. Changer le filtre';
  }

  @override
  String get roomFilterDrawerButtonSemanticLabel => 'Filtrer les salons';

  @override
  String roomFilterDrawerActiveSummary(Object count, Object summary) {
    return '$summary · $count';
  }

  @override
  String get roomFilterDrawerClearSemanticLabel => 'Effacer le filtre';

  @override
  String get roomFilterDrawerClearLabel => 'Effacer';

  @override
  String get roomFilterDrawerDimensionType => 'Type';

  @override
  String get roomFilterDrawerDimensionNature => 'Nature';

  @override
  String get roomFilterDrawerDimensionStatus => 'Statut';

  @override
  String get roomFilterDrawerPanelClear => 'Effacer';

  @override
  String get roomFilterDrawerPanelDone => 'Terminé';

  @override
  String roomFilterDrawerFacetSemanticLabel(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count salons',
      one: '$count salon',
    );
    return '$label, $_temp0';
  }

  @override
  String roomFilterDrawerEmptyStateTitle(Object summary) {
    return 'Rien ne correspond à $summary';
  }

  @override
  String roomFilterDrawerShowAllSemanticLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Afficher tous les $count salons',
      one: 'Afficher $count salon',
    );
    return '$_temp0';
  }

  @override
  String roomFilterDrawerShowAllLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Afficher tous les $count salons',
      one: 'Afficher $count salon',
    );
    return '$_temp0';
  }

  @override
  String get createRoomSheetTitle => 'Nouveau salon';

  @override
  String get createRoomSheetTaglineSecret => 'Rien ne sera conservé';

  @override
  String get createRoomSheetTaglineRegular => 'Un espace qui reste';

  @override
  String get createRoomSheetNameLabel => 'Nom';

  @override
  String get createRoomSheetNameHint => 'Donne-lui un nom honnête';

  @override
  String get createRoomSheetDescriptionLabel => 'Description · optionnel';

  @override
  String get createRoomSheetDescriptionHint => 'Une ligne sur le salon';

  @override
  String get createRoomSheetVisibilityLabel => 'Visibilité';

  @override
  String get createRoomSheetVisibilityPublicTitle => 'Public';

  @override
  String get createRoomSheetVisibilityPublicSub =>
      'Tout le monde peut le trouver';

  @override
  String get createRoomSheetVisibilityPrivateTitle => 'Privé';

  @override
  String get createRoomSheetVisibilityPrivateSub => 'Sur invitation uniquement';

  @override
  String get createRoomSheetTypeLabel => 'Type';

  @override
  String get createRoomSheetTypeStandardTitle => 'Standard';

  @override
  String get createRoomSheetTypeStandardSub => 'Les messages restent';

  @override
  String get createRoomSheetTypeEphemeralTitle => 'Éphémère';

  @override
  String get createRoomSheetTypeEphemeralSub => 'S\'autodétruisent';

  @override
  String get createRoomSheetMessageLifeLabel => 'Durée de vie';

  @override
  String createRoomSheetTtlSeconds(Object seconds) {
    return '$seconds s';
  }

  @override
  String createRoomSheetTtlMinutes(Object minutes) {
    return '$minutes min';
  }

  @override
  String createRoomSheetTtlHours(Object hours) {
    return '$hours h';
  }

  @override
  String get createRoomSheetPasswordLabel => 'Mot de passe · optionnel';

  @override
  String get createRoomSheetPasswordHint =>
      'Verrouille-le avec une phrase secrète';

  @override
  String get createRoomSheetNameRequiredError => 'Le nom est requis';

  @override
  String get createRoomSheetOpenRoomSemanticLabel => 'Ouvrir le salon';

  @override
  String get createRoomSheetOpenRoomButton => 'Ouvrir le salon';

  @override
  String get familyScreenTitle => 'FAMILLE';

  @override
  String familyScreenPendingBanner(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count choses attendent ton accord',
      one: '1 chose attend ton accord',
    );
    return '$_temp0';
  }

  @override
  String get familyScreenPresenceOnline => 'en ligne';

  @override
  String get familyScreenPresenceNotPaired => 'pas encore jumelé';

  @override
  String get familyScreenPresenceJustNow => 'à l\'instant';

  @override
  String familyScreenPresenceMinutesAgo(Object minutes) {
    return 'il y a $minutes min';
  }

  @override
  String familyScreenPresenceHoursAgo(Object hours) {
    return 'il y a $hours h';
  }

  @override
  String familyScreenPresenceDaysAgo(Object days) {
    return 'il y a $days j';
  }

  @override
  String get familyScreenPairButton => 'JUMELER';

  @override
  String get familyScreenReleaseButton => 'DÉTACHER';

  @override
  String get familyScreenSettingsButton => 'RÉGLAGES';

  @override
  String get familyScreenAddChildButton => 'AJOUTER UN ENFANT';

  @override
  String get familyScreenEmptyStateTitle => 'pas encore d\'enfant';

  @override
  String bananasAskHeadline(String child, String item) {
    return '$child demande $item';
  }

  @override
  String bananasPrice(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bananes',
      one: '1 banane',
    );
    return '$_temp0';
  }

  @override
  String get bananasYes => 'Oui';

  @override
  String get bananasYesGetBananas => 'Oui · prendre des bananes et débloquer';

  @override
  String get bananasSendBananas => 'Envoyer des bananes';

  @override
  String get bananasNotNow => 'Pas maintenant';

  @override
  String bananasYesFooter(String child) {
    return 'Oui paie avec tes propres bananes. C’est débloqué sur le compte de $child, sur tous ses appareils.';
  }

  @override
  String bananasShortFooter(int balance, String child) {
    return 'Tu as 🍌 $balance. Prends-en d’autres et ça va directement à $child.';
  }

  @override
  String bananasSendTitle(String child) {
    return 'Envoyer des bananes à $child';
  }

  @override
  String get bananasCustom => 'Autre';

  @override
  String get bananasCustomHint => 'Combien ? (1 à 1000)';

  @override
  String bananasSendAction(int count) {
    return 'Envoyer 🍌 $count';
  }

  @override
  String bananasSentToast(String child, int count) {
    return '🍌 $count envoyées à $child';
  }

  @override
  String bananasApprovedToast(String child, String item) {
    return '$item débloqué pour $child';
  }

  @override
  String bananasDeclinedToast(String child) {
    return '$child est prévenu : pas maintenant';
  }

  @override
  String get bananasErrNoBananas => 'Tu n’as pas assez de bananes pour ça.';

  @override
  String get bananasErrAnswered => 'Quelqu’un a déjà répondu.';

  @override
  String get bananasErrGeneric => 'Ça n’a pas marché. Réessaie.';

  @override
  String get bananasItemFallback => 'un déblocage';

  @override
  String get bananasKindFighter => 'Combattant Jungle Fist';

  @override
  String get bananasKindStage => 'Décor Jungle Fist';

  @override
  String get bananasKindLook => 'Style Jungle Fist';

  @override
  String get bananasKindGame => 'Jeu de chat';

  @override
  String get bananasKindBundle => 'Pack';

  @override
  String get bananasTitle => 'Bananes';

  @override
  String get bananasBalance => 'Solde';

  @override
  String get bananasAsking => 'Demandes';

  @override
  String bananasAskingFooter(String child) {
    return 'Activé, $child peut te demander des déblocages. Désactivé, les éléments verrouillés montrent juste un cadenas.';
  }

  @override
  String get bananasAllowance => 'Argent de poche hebdo';

  @override
  String bananasAllowanceValue(int count) {
    return '🍌 $count par semaine';
  }

  @override
  String get bananasOff => 'Non';

  @override
  String get bananasAllowanceFooter =>
      'Payé avec tes bananes à sa prochaine ouverture du portefeuille. Si tu n’en as pas assez, ça attend.';

  @override
  String get bananasSpendHeader => 'Peut dépenser ses propres bananes pour';

  @override
  String get bananasSpendAll => 'Tout';

  @override
  String get bananasSpendLifelines => 'Seulement les coups de pouce';

  @override
  String get bananasSpendNone => 'Rien';

  @override
  String get bananasSpendFooter =>
      '« Seulement les coups de pouce » garde les déblocages derrière une demande. Leur banane du jour et leur argent de poche sont à eux.';

  @override
  String get bananasAutoYes => 'Oui automatique jusqu’à';

  @override
  String get bananasAutoYesFooter =>
      'Les demandes sous le budget hebdo sont acceptées et payées automatiquement avec tes bananes.';

  @override
  String get bananasHistory => 'Historique';

  @override
  String get bananasHistoryEmpty => 'Rien pour l’instant.';

  @override
  String get bananasLedgerGift => 'Cadeau d’un adulte';

  @override
  String get bananasLedgerAllowance => 'Argent de poche hebdo';

  @override
  String bananasLedgerUnlock(String item) {
    return '$item débloqué';
  }

  @override
  String get bananasLedgerEarned => 'Gagnées';

  @override
  String get bananasLedgerSpent => 'Dépensées';

  @override
  String get bananasWaitingTitle => 'En attente d’un adulte';

  @override
  String get bananasWithdraw => 'Retirer';

  @override
  String bananasYesTitle(String guardian) {
    return '$guardian a dit oui !';
  }

  @override
  String bananasYesBody(String item) {
    return '$item est à toi, sur tous tes appareils.';
  }

  @override
  String bananasGiftTitle(String guardian) {
    return '$guardian t’a envoyé des bananes !';
  }

  @override
  String get bananasGiftBody => 'Dépense-les comme tu veux.';

  @override
  String get bananasPlayNow => 'Jouer maintenant';

  @override
  String get bananasThanks => 'Dire merci 💛';

  @override
  String get bananasThanksMessage => 'Merci ! 💛';

  @override
  String get bananasThanksSent => 'Envoyé 💛';

  @override
  String get bananasGrownUp => 'Un adulte';

  @override
  String get familyScreenEmptyStateBody =>
      'Crée un compte pour ton enfant, puis associe-le à son téléphone.';

  @override
  String get reactionDetailsSheetTitle => 'Réactions';

  @override
  String get reactionDetailsSheetEmptyState => 'Il n\'y a plus rien ici';

  @override
  String reactionDetailsSheetPeopleCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '1 personne',
    );
    return '$_temp0';
  }

  @override
  String get reactionDetailsSheetFilterAll => 'Tous';

  @override
  String get reactionDetailsSheetYouBadge => 'Toi';

  @override
  String get reactionDetailsSheetAddYours => 'Ajouter le tien';

  @override
  String get reactionDetailsSheetRemoveYours => 'Retirer le tien';

  @override
  String get roomLayoutScreenTitle => 'liste des discussions.';

  @override
  String get roomLayoutScreenSubtitle =>
      'comment tes salons s\'organisent, et comment tu les filtres';

  @override
  String get roomLayoutScreenLayoutSectionLabel => 'DISPOSITION';

  @override
  String get roomLayoutScreenRowLayoutLabel => 'VUE LISTE';

  @override
  String get roomLayoutScreenRowLayoutDescription =>
      'une seule colonne, pleine largeur. facile à lire d\'un coup d\'œil.';

  @override
  String get roomLayoutScreenGridLayoutLabel => 'VUE GRILLE';

  @override
  String get roomLayoutScreenGridLayoutDescription =>
      'deux colonnes, compacte. plus de salons en un coup d\'œil.';

  @override
  String get roomLayoutScreenFilterControlSectionLabel =>
      'CONTRÔLE DES FILTRES';

  @override
  String get roomLayoutScreenChipRowLabel => 'RANGÉE DE PUCES';

  @override
  String get roomLayoutScreenChipRowDescription =>
      'toujours visible. un tap pour n\'importe quel filtre, une seule rangée d\'espace.';

  @override
  String get roomLayoutScreenDrawerButtonLabel => 'BOUTON TIROIR';

  @override
  String get roomLayoutScreenDrawerButtonDescription =>
      'un bouton qui s\'ouvre. rien ne gêne la vue tant que tu ne le demandes pas.';

  @override
  String get roomLayoutScreenQuietRoomSectionLabel => 'SALONS SILENCIEUX';

  @override
  String get roomLayoutScreenPlainCornerLabel => 'coin vide';

  @override
  String get roomLayoutScreenPlainCornerDescription =>
      'un salon sans messages reste nu';

  @override
  String get roomLayoutScreenActiveBadge => 'ACTIF';

  @override
  String get pinnedBannerJumpToPinnedSemanticLabel =>
      'Aller au message épinglé';

  @override
  String get pinnedBannerAllPinnedSemanticLabel => 'Tous les messages épinglés';

  @override
  String get pinnedBannerTitleSingle => 'Message épinglé';

  @override
  String pinnedBannerTitleWithIndex(Object count, Object index) {
    return 'Message épinglé  $index/$count';
  }

  @override
  String get pinnedBannerChatStyleTitle => 'style de discussion.';

  @override
  String get pinnedBannerChatStyleSubtitle => 'à quoi ressemble le salon';

  @override
  String get pinnedBannerClassicLabel => 'CLASSIQUE';

  @override
  String get pinnedBannerClassicSubtitle =>
      'en-tête à bordure, barre de saisie plate.';

  @override
  String get pinnedBannerCompactLabel => 'COMPACT';

  @override
  String get pinnedBannerCompactSubtitle =>
      'capsules dépolies flottant au-dessus de la conversation.';

  @override
  String get pinnedBannerActiveBadge => 'ACTIF';

  @override
  String get audioMessageMissingLabel => '[audio manquant]';

  @override
  String get audioMessageUnavailableLabel => 'Audio indisponible';

  @override
  String get audioMessageRetryHint => 'Appuie pour réessayer';

  @override
  String get audioMessageLoadingLabel => 'Chargement…';

  @override
  String get audioMessageUsernameRequiredError => 'Entre ton pseudo.';

  @override
  String get audioMessagePasswordRequiredError => 'Entre ton mot de passe.';

  @override
  String get audioMessageCancelSemanticLabel => 'Annuler';

  @override
  String get audioMessageHeroCreateLine1 => 'presque\n';

  @override
  String get audioMessageHeroCreateLine2 => 'au bout.';

  @override
  String get audioMessageHeroLinkLine1 => 'de retour\n';

  @override
  String get audioMessageHeroLinkLine2 => 'parmi nous.';

  @override
  String get audioMessageCreateSubtitle =>
      'Choisis un pseudo pour que ta famille et tes amis puissent te trouver.';

  @override
  String audioMessageLinkSubtitle(Object provider) {
    return 'Connecte-toi une fois et $provider sera lié à ton compte.';
  }

  @override
  String get audioMessageUsernameHint => 'Pseudo';

  @override
  String get audioMessageDisplayNameHint => 'Nom affiché (facultatif)';

  @override
  String get audioMessagePasswordHint => 'Mot de passe';

  @override
  String get audioMessageSwitchToLinkPrompt => 'C\'est le mien, je me connecte';

  @override
  String get audioMessageCreateAccountButton => 'Créer un compte';

  @override
  String audioMessageSignInLinkButton(Object provider) {
    return 'SE CONNECTER ET LIER $provider';
  }

  @override
  String get audioMessageSwitchToLinkModeLink => 'Tu as déjà un compte ?';

  @override
  String get audioMessageSwitchToCreateModeLink =>
      'Nouveau ici ? Crée un compte';

  @override
  String get approvalsScreenTitle => 'APPROBATIONS';

  @override
  String get approvalsScreenEmptyTitle => 'rien en attente';

  @override
  String get approvalsScreenEmptySubtitle => 'tu es à jour';

  @override
  String get approvalsScreenErrorNotGuardian =>
      'ce n\'est pas à toi de décider';

  @override
  String get approvalsScreenErrorAlreadyHandled => 'déjà traité ailleurs';

  @override
  String get approvalsScreenErrorGeneric =>
      'impossible d\'enregistrer, réessaie';

  @override
  String approvalsScreenHeadlineContactOutgoing(Object child, Object other) {
    return '$child veut ajouter $other';
  }

  @override
  String approvalsScreenHeadlineContactIncoming(Object child, Object other) {
    return '$other veut ajouter $child';
  }

  @override
  String approvalsScreenHeadlineJoinRoom(Object child, Object room) {
    return '$child veut rejoindre $room';
  }

  @override
  String get approvalsScreenSomeoneLower => 'quelqu\'un';

  @override
  String get approvalsScreenSomeoneCapital => 'Quelqu\'un';

  @override
  String get approvalsScreenRoomFallback => 'un salon';

  @override
  String get approvalsScreenConsequenceContactOutgoing =>
      'Cette personne recevra la demande. C\'est toujours elle qui décide d\'accepter ou non.';

  @override
  String approvalsScreenConsequenceContactIncoming(Object child) {
    return '$child verra la demande et pourra l\'accepter ou l\'ignorer.';
  }

  @override
  String get approvalsScreenConsequenceJoinRoom =>
      'Cette personne pourra y lire et y écrire jusqu\'à ce que tu retires cette autorisation.';

  @override
  String get approvalsScreenNotYetButton => 'PAS ENCORE';

  @override
  String get approvalsScreenAllowButton => 'AUTORISER';

  @override
  String get approvalsScreenForwardDirectMessageFallback => 'Message privé';

  @override
  String approvalsScreenForwardTitle(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Transférer $count messages',
      one: 'Transférer le message',
    );
    return '$_temp0';
  }

  @override
  String get approvalsScreenForwardNoChatsYet =>
      'Pas encore d’autres discussions';

  @override
  String get approvalsScreenForwardNoMatches => 'Rien ne correspond';

  @override
  String approvalsScreenForwardMaxTargetsHint(Object max) {
    return 'Jusqu’à $max discussions à la fois';
  }

  @override
  String get approvalsScreenForwardSearchHint => 'Rechercher des discussions';

  @override
  String approvalsScreenForwardDeselectSemantic(Object title) {
    return 'Désélectionner $title';
  }

  @override
  String approvalsScreenForwardSelectSemantic(Object title) {
    return 'Sélectionner $title';
  }

  @override
  String get approvalsScreenForwardFadesBadge => 'Éphémère';

  @override
  String get approvalsScreenForwardSendSemantic => 'Envoyer';

  @override
  String approvalsScreenForwardSendButton(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer à $count',
      zero: 'Envoyer',
    );
    return '$_temp0';
  }

  @override
  String get linkedAccountsScreenTitle => 'COMPTES LIÉS';

  @override
  String get linkedAccountsScreenSubtitle =>
      'Les comptes que tu as liés à celui-ci, pour te connecter sans mot de passe.';

  @override
  String get linkedAccountsScreenEmptyState =>
      'Il n’y a rien à lier sur cet appareil.';

  @override
  String get linkedAccountsScreenStatusChecking => 'Vérification…';

  @override
  String linkedAccountsScreenStatusLinked(Object provider) {
    return 'Tu peux te connecter avec $provider sur n’importe lequel de tes appareils.';
  }

  @override
  String linkedAccountsScreenStatusNotLinked(Object provider) {
    return 'Ajoute $provider pour ne plus avoir à taper ton mot de passe.';
  }

  @override
  String linkedAccountsScreenUnlinkTitle(Object provider) {
    return 'DÉLIER $provider';
  }

  @override
  String get linkedAccountsScreenUnlinkAction => 'DÉLIER';

  @override
  String linkedAccountsScreenUnlinkSubtitle(Object provider) {
    return 'Entre ton mot de passe pour arrêter de te connecter avec $provider.';
  }

  @override
  String linkedAccountsScreenLinkTitle(Object provider) {
    return 'LIER $provider';
  }

  @override
  String get linkedAccountsScreenLinkAction => 'LIER';

  @override
  String linkedAccountsScreenLinkSubtitle(Object provider) {
    return 'Entre ton mot de passe pour ajouter $provider comme méthode de connexion.';
  }

  @override
  String get linkedAccountsScreenPillChecking => 'VÉRIFICATION';

  @override
  String get linkedAccountsScreenPillLinked => 'LIÉ';

  @override
  String get linkedAccountsScreenPillNotLinked => 'NON LIÉ';

  @override
  String get linkedAccountsScreenCallSheetVoiceLabel => 'Vocal';

  @override
  String get linkedAccountsScreenCallSheetVideoLabel => 'Vidéo';

  @override
  String get linkedAccountsScreenCallSheetTitle => 'Démarrer un appel';

  @override
  String get linkedAccountsScreenCallSheetCallEveryoneTitle =>
      'Appeler tout le monde';

  @override
  String get linkedAccountsScreenCallSheetCallEveryoneSubtitle =>
      'Fait sonner tous les membres de ce salon';

  @override
  String get linkedAccountsScreenCallSheetChoosePeopleTitle =>
      'Choisir des personnes';

  @override
  String get linkedAccountsScreenCallSheetChoosePeopleSubtitle =>
      'Choisis qui inviter';

  @override
  String get linkedAccountsScreenCallSheetCallFullError =>
      'Cet appel est complet (6 personnes max)';

  @override
  String get linkedAccountsScreenCallSheetStartFailedError =>
      'Impossible de démarrer l’appel';

  @override
  String get linkedAccountsScreenCallSheetInviteTitle => 'Inviter à l’appel';

  @override
  String get linkedAccountsScreenCallSheetNoOtherMembers =>
      'Aucun autre membre ici';

  @override
  String get linkedAccountsScreenCallSheetSelectPeople =>
      'Choisir des personnes';

  @override
  String get linkedAccountsScreenCallSheetStartCallLabel => 'Démarrer l’appel';

  @override
  String linkedAccountsScreenCallSheetStartCallCount(Object count) {
    return 'Démarrer l’appel ($count)';
  }

  @override
  String get childPairScreenGreetingLine1 => 'salut';

  @override
  String get childPairScreenGreetingLine2 => 'toi.';

  @override
  String get childPairScreenIntro =>
      'Demande à une grande personne d’ouvrir MonkeyHub et de toucher « associer un appareil ». Ensuite, scanne son code, ou tape les six chiffres qu’elle te dicte.';

  @override
  String get childPairScreenOrDivider => 'ou';

  @override
  String get childPairScreenGenericError =>
      'Une erreur est survenue. Réessaie.';

  @override
  String get profileScreenDeleteAccountFailed =>
      'Une erreur est survenue. Réessaie.';

  @override
  String get childPairScreenAccountGoneError => 'Ce compte n’existe plus.';

  @override
  String get childPairScreenScanButtonLabel => 'SCANNER SON CODE';

  @override
  String get childPairScreenNoCameraMessage =>
      'Pas de caméra ici. Tape plutôt les six chiffres.';

  @override
  String get childPairScreenStopScanning => 'Arrêter le scan';

  @override
  String get childPairScreenSubmitButtonLabel => 'LAISSE-MOI ENTRER';

  @override
  String get childPairScreenBackToSignIn => '← retour à la connexion';

  @override
  String get fileMessageUnavailable => 'le fichier n’est plus disponible';

  @override
  String get fileMessageOpenFailed => 'impossible d’ouvrir ce fichier';

  @override
  String get fileMessageDefaultName => 'document';

  @override
  String fileMessageSaveSemanticLabel(Object name) {
    return 'Enregistrer $name';
  }

  @override
  String fileMessageViewSemanticLabel(Object name) {
    return 'Afficher $name';
  }

  @override
  String get textFileViewerDownloadTooltip => 'Télécharger';

  @override
  String get textFileViewerTruncatedNotice =>
      'Affichage d\'un extrait du fichier. Téléchargez-le pour voir le reste.';

  @override
  String get fileMessageUploadFailedLabel => 'échec';

  @override
  String get fileMessageSendingLabel => 'envoi en cours…';

  @override
  String fileMessageSizeSendingLabel(Object size) {
    return '$size · envoi en cours…';
  }

  @override
  String fileMessageAgoMinutes(Object count) {
    return 'il y a $count min';
  }

  @override
  String fileMessageAgoHours(Object count) {
    return 'il y a $count h';
  }

  @override
  String fileMessageAgoDays(Object count) {
    return 'il y a $count j';
  }

  @override
  String get fileMessageStandardBadge => 'Standard';

  @override
  String fileMessageDraftMessagesTapToView(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count brouillons de messages · appuie pour voir',
      one: '$count brouillon de message · appuie pour voir',
    );
    return '$_temp0';
  }

  @override
  String get fileMessageApproveButton => 'Accepter';

  @override
  String get fileMessageDeclineButton => 'Refuser';

  @override
  String fileMessageSentAgoLabel(Object ago) {
    return 'Envoyé $ago';
  }

  @override
  String fileMessageMessagesPending(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages en attente',
      one: '$count message en attente',
    );
    return '$_temp0';
  }

  @override
  String get fileMessageCancelRequestButton => 'Annuler la demande';

  @override
  String get destructiveSheetCannotBeUndone => 'ça ne peut pas être annulé';

  @override
  String get destructiveSheetCancelSemanticLabel => 'Annuler';

  @override
  String get destructiveSheetCancelButtonLabel => 'ANNULER';

  @override
  String get destructiveSheetHideLabel => 'MASQUER';

  @override
  String get destructiveSheetViewLabel => 'VOIR';

  @override
  String get destructiveSheetPairingMintError =>
      'Impossible de créer un code. Réessaie.';

  @override
  String get destructiveSheetPairingReleaseTitle => 'LIBÉRER';

  @override
  String get destructiveSheetPairingPairTitle => 'JUMELER';

  @override
  String destructiveSheetPairingReleaseInstructions(Object name) {
    return 'Sur le téléphone de $name, ouvre son profil, appuie sur « rendre ce téléphone », puis tape ces chiffres.';
  }

  @override
  String destructiveSheetPairingPairInstructions(Object name) {
    return 'Sur le téléphone de $name, ouvre MonkeyHub et scanne ceci, ou tape les chiffres.';
  }

  @override
  String get destructiveSheetPairingCodeExpired => 'Ce code a expiré';

  @override
  String destructiveSheetPairingExpiresIn(Object time) {
    return 'Expire dans $time';
  }

  @override
  String get destructiveSheetPairingNewCodeButton => 'Nouveau code';

  @override
  String get destructiveSheetPairingOneUseNote =>
      'Usage unique. Créer un nouveau code annule l’ancien.';

  @override
  String get deepOceanThemeAttachButtonLabel => 'Joindre';

  @override
  String get deepOceanThemeCameraButtonLabel => 'Appareil photo';

  @override
  String get deepOceanThemeSendButtonLabel => 'Envoyer';

  @override
  String get deepOceanThemeEphemeralHint => 'Chuchote un truc';

  @override
  String get deepOceanThemeDefaultHint => 'Dis quelque chose';

  @override
  String get deepOceanThemeMessageHint => 'Message';

  @override
  String photoChromeMediaPositionLabel(Object current, Object total) {
    return '$current / $total';
  }

  @override
  String get photoChromeMediaGoneLabel => 'Ce fichier a disparu';

  @override
  String get photoChromeMediaYouLabel => 'Toi';

  @override
  String get photoChromeCloseSemanticLabel => 'Fermer';

  @override
  String get photoChromeFillToggleSemanticLabel => 'Ajuster ou remplir l’écran';

  @override
  String get photoChromeShowInChatSemanticLabel =>
      'Afficher dans la conversation';

  @override
  String photoChromeThumbnailSemanticLabel(Object current, Object total) {
    return 'Élément $current sur $total';
  }

  @override
  String photoTrayCountLabel(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get photoDeckBackToFirst => 'Revenir à la première';

  @override
  String get inlinePickerCommentHint => 'Ajouter un commentaire ou envoyer';

  @override
  String get attachmentMenuGalleryLabel => 'Galerie';

  @override
  String inlinePickerVideoCompressNote(String size) {
    return 'Plus de $size : la vidéo sera compressée pour l’envoi';
  }

  @override
  String messageMenuAlbumAll(int count) {
    return 'Tous ($count)';
  }

  @override
  String get messageMenuAlbumOne => 'Celui-ci';

  @override
  String replyAlbumItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments',
      one: '1 élément',
    );
    return '$_temp0';
  }

  @override
  String get photoTrayDiscardSemanticLabel => 'Abandonner ces photos';

  @override
  String get photoTrayRemoveSemanticLabel => 'Retirer cette photo';

  @override
  String get photoTrayEditSemanticLabel =>
      'Recadrer cette photo ou dessiner dessus';

  @override
  String get photoTrayAddMoreSemanticLabel => 'Ajouter d’autres photos';

  @override
  String photoTrayLimitSnack(Object count) {
    return 'Vous pouvez envoyer $count photos à la fois';
  }

  @override
  String get photoTrayLoadFailedSnack =>
      'Certaines de ces photos n’ont pas pu être ouvertes';

  @override
  String get mediaPickFailedMessage => 'Impossible de l’ouvrir. Réessaie';

  @override
  String typingIndicatorOnePersonTyping(Object name) {
    return '$name est en train d’écrire';
  }

  @override
  String typingIndicatorTwoPeopleTyping(Object name1, Object name2) {
    return '$name1 et $name2 sont en train d’écrire';
  }

  @override
  String typingIndicatorManyPeopleTyping(
    Object extra,
    Object name1,
    Object name2,
  ) {
    return '$name1, $name2 +$extra sont en train d’écrire';
  }

  @override
  String get typingIndicatorUnknownCallerFallbackName => 'Appel entrant';

  @override
  String get typingIndicatorIncomingVideoCallLabel => 'Appel vidéo entrant';

  @override
  String get typingIndicatorIncomingVoiceCallLabel => 'Appel vocal entrant';

  @override
  String get typingIndicatorDeclineButtonLabel => 'Refuser';

  @override
  String get typingIndicatorDeclineButtonDeclining => 'Refus en cours…';

  @override
  String get typingIndicatorAcceptButtonLabel => 'Accepter';

  @override
  String get typingIndicatorAcceptButtonConnecting => 'Connexion…';

  @override
  String get messageStampNavigationTitle => 'navigation.';

  @override
  String get messageStampNavigationSubtitle =>
      'comment tu navigues entre chat, découvrir, fil et réglages';

  @override
  String get messageStampRadialOrbLabel => 'ORBE RADIAL';

  @override
  String get messageStampRadialOrbDescription =>
      'maintiens puis glisse depuis le coin. discret au repos, un geste que tu apprivoises avec le temps.';

  @override
  String get messageStampBottomPillLabel => 'CAPSULE DU BAS';

  @override
  String get messageStampBottomPillDescription =>
      'appui classique. toujours visible, rien à apprendre.';

  @override
  String get messageStampActiveLabel => 'ACTIF';

  @override
  String get messageStampUploadingLabel => 'téléversement';

  @override
  String get messageStampSendingLabel => 'envoi';

  @override
  String get messageStampFailedToSendLabel => 'échec de l\'envoi';

  @override
  String get messageStampSentLabel => 'envoyé';

  @override
  String get messageStampDeliveredLabel => 'distribué';

  @override
  String get messageStampSeenLabel => 'vu';

  @override
  String get messageStampSavedLabel => 'enregistré';

  @override
  String messageStampCountdownSeconds(Object count) {
    return '${count}s';
  }

  @override
  String messageStampCountdownMinutes(Object count) {
    return '${count}min';
  }

  @override
  String get voiceRecorderScreenMicPermissionDeniedSnackbar =>
      'Permission du microphone refusée';

  @override
  String get voiceRecorderScreenStatusRecording => 'Enregistrement';

  @override
  String get voiceRecorderScreenStatusReady => 'Prêt';

  @override
  String get voiceRecorderScreenStatusTapToStart => 'Appuie pour commencer';

  @override
  String get voiceRecorderScreenReRecordButton => 'Réenregistrer';

  @override
  String get voiceRecorderScreenStopButton => 'Arrêter';

  @override
  String get voiceRecorderScreenSendButton => 'Envoyer';

  @override
  String get voiceRecorderScreenRecordButton => 'Enregistrer';

  @override
  String get cyberpunkThemeMentionPickerEveryoneTitle => 'Tout le monde';

  @override
  String get cyberpunkThemeMentionPickerNotifiesAllBadge => 'NOTIFIE TOUS';

  @override
  String get cyberpunkThemeMentionPickerOwnerBadge => 'PROPRIÉTAIRE';

  @override
  String get releaseDeviceScreenFallbackChildName => 'cette personne';

  @override
  String releaseDeviceScreenIntro(Object name) {
    return 'Ça déconnecte $name de ce téléphone et le libère. L\'appareil revient à l\'écran de connexion normal, et n\'importe qui peut l\'utiliser.';
  }

  @override
  String get releaseDeviceScreenAccountKeptNote =>
      'Son compte, ses messages et ses amis sont tous conservés. La reconnexion est possible à tout moment.';

  @override
  String releaseDeviceScreenAskGrownUp(Object name) {
    return 'Demande à une grande personne d\'ouvrir MonkeyHub, de trouver $name dans la famille, et d\'appuyer sur « libérer ».';
  }

  @override
  String get releaseDeviceScreenOrDivider => 'ou';

  @override
  String get releaseDeviceScreenOnePhoneNote =>
      'S\'il n\'y a que ce téléphone, une grande personne peut se connecter ici à la place.';

  @override
  String get releaseDeviceScreenUsernameHint =>
      'le nom d\'utilisateur d\'une grande personne';

  @override
  String get releaseDeviceScreenPasswordHint => 'son mot de passe';

  @override
  String get releaseDeviceScreenSignOutSemanticLabel => 'Se déconnecter';

  @override
  String get releaseDeviceScreenChecking => 'VÉRIFICATION…';

  @override
  String releaseDeviceScreenSignOutButton(Object name) {
    return 'DÉCONNECTER $name';
  }

  @override
  String get releaseDeviceScreenHeaderTitle => 'RENDS CE TÉLÉPHONE';

  @override
  String get releaseDeviceScreenErrorCodeExpired =>
      'Ce code a expiré. Demandes-en un nouveau.';

  @override
  String get releaseDeviceScreenErrorCodeInvalid =>
      'Ce code n\'a pas fonctionné. Il a peut-être déjà été utilisé.';

  @override
  String get releaseDeviceScreenErrorNotAGuardian =>
      'Ça n\'a pas fonctionné. Vérifie le nom d\'utilisateur et le mot de passe.';

  @override
  String get releaseDeviceScreenErrorGeneric =>
      'Un problème est survenu. Réessaie.';

  @override
  String get activeCallPillMoveHereSemanticLabel =>
      'Déplacer l\'appel vers cet appareil';

  @override
  String activeCallPillCallWith(Object name) {
    return 'Appel avec $name';
  }

  @override
  String activeCallPillOnDevice(Object device) {
    return 'Sur $device';
  }

  @override
  String get activeCallPillMoveHereLabel => 'Déplacer ici';

  @override
  String get activeCallPillUnknownCaller => 'Inconnu';

  @override
  String get activeCallPillPlatformIphone => 'iPhone';

  @override
  String get activeCallPillPlatformIosSimulator => 'Simulateur iOS';

  @override
  String get activeCallPillPlatformAndroid => 'Appareil Android';

  @override
  String get activeCallPillPlatformMac => 'Mac';

  @override
  String get activeCallPillPlatformWindows => 'PC Windows';

  @override
  String get activeCallPillPlatformLinux => 'Appareil Linux';

  @override
  String get activeCallPillPlatformBrowser => 'Navigateur';

  @override
  String get activeCallPillPlatformOther => 'un autre appareil';

  @override
  String get activeCallPillPinnedHeader => 'Épinglés';

  @override
  String activeCallPillPinnedHeaderCount(Object count) {
    return 'Épinglés · $count';
  }

  @override
  String get activeCallPillNothingPinned => 'Plus rien d\'épinglé';

  @override
  String activeCallPillJumpToMessageSemanticLabel(Object name) {
    return 'Aller au message de $name';
  }

  @override
  String activeCallPillUnpinMessageSemanticLabel(Object name) {
    return 'Désépingler le message de $name';
  }

  @override
  String get callButtonErrorBusy => 'Occupé sur un autre appel';

  @override
  String get callButtonErrorCallFailed => 'Impossible de démarrer l\'appel';

  @override
  String get callButtonErrorNotMember => 'Pas membre de ce salon';

  @override
  String get callButtonErrorGeneric => 'Impossible de démarrer l\'appel';

  @override
  String get callButtonAlreadyOnCall => 'Tu es déjà en appel';

  @override
  String get callButtonBusyElsewhere => 'Appel en cours sur un autre appareil';

  @override
  String get callButtonVoiceCallTooltip => 'Appel vocal';

  @override
  String get callButtonVideoCallTooltip => 'Appel vidéo';

  @override
  String get callButtonTooltip => 'appel';

  @override
  String get callButtonReplyStyleTitle => 'style de réponse.';

  @override
  String get callButtonReplyStyleSubtitle =>
      'comment une réponse affiche le message d\'origine';

  @override
  String get callButtonReplyStylePhantomEchoLabel => 'ÉCHO FANTÔME';

  @override
  String get callButtonReplyStylePhantomEchoDescription =>
      'une bulle fantôme du message d\'origine flotte au-dessus, avec un connecteur courbe et l\'icône de branche au point de jonction.';

  @override
  String get callButtonReplyStyleStickyNoteLabel => 'POST-IT';

  @override
  String get callButtonReplyStyleStickyNoteDescription =>
      'une carte façon polaroid, légèrement inclinée, épinglée au coin de la bulle.';

  @override
  String get callButtonReplyStyleComicTailLabel => 'QUEUE BD';

  @override
  String get callButtonReplyStyleComicTailDescription =>
      'une petite bulle du message d\'origine avec une queue triangulaire façon BD, pointant vers le bas.';

  @override
  String get callButtonReplyStyleClassicLabel => 'CLASSIQUE';

  @override
  String get callButtonReplyStyleClassicDescription =>
      'capsule de citation teintée à la couleur d\'accent, avec une barre de connexion et l\'avatar : le style bien connu façon WhatsApp.';

  @override
  String get callButtonReplyStyleActiveBadge => 'ACTIF';

  @override
  String get callButtonReplyPreviewSampleMessage =>
      'au fait, t\'as vu la nouvelle démo ?';

  @override
  String get callButtonReplyPreviewSampleReply => 'ouais, ce flou déchire.';

  @override
  String get childSetupScreenErrorPickUsername =>
      'Choisis-lui un nom d\'utilisateur.';

  @override
  String get childSetupScreenErrorUsernameTaken =>
      'Ce nom d\'utilisateur est déjà pris.';

  @override
  String get childSetupScreenErrorChildNotAllowed =>
      'Seul le compte d\'une grande personne peut ajouter un enfant.';

  @override
  String get childSetupScreenErrorGeneric =>
      'Impossible de créer le compte. Réessaie.';

  @override
  String get childSetupScreenTitle => 'AJOUTER UN ENFANT';

  @override
  String get childSetupScreenHeading => 'qui\nest-ce ?';

  @override
  String get childSetupScreenNameLabel => 'NOM';

  @override
  String get childSetupScreenNameHint => 'comment tu l\'appelles';

  @override
  String get childSetupScreenUsernameLabel => 'NOM D\'UTILISATEUR';

  @override
  String get childSetupScreenUsernameHint =>
      'comment les amis retrouvent ton enfant';

  @override
  String get childSetupScreenWhatTheyGetTitle => 'CE QUE TON ENFANT AURA';

  @override
  String get childSetupScreenBulletTalkImmediately =>
      'Ton enfant pourra te parler tout de suite, à toi et à ses frères et sœurs.';

  @override
  String get childSetupScreenBulletNeedsApproval =>
      'Tout le reste demande d\'abord ton accord, aussi bien pour les personnes que ton enfant veut ajouter que pour celles qui veulent l\'ajouter.';

  @override
  String get childSetupScreenBulletPublicRoomsOff =>
      'Les salons publics sont désactivés jusqu\'à ce que tu les actives.';

  @override
  String get childSetupScreenBulletCantSignOut =>
      'Ton enfant ne peut pas se déconnecter, et tu peux toujours voir comment ça se passe.';

  @override
  String get childSetupScreenCreateButton => 'CRÉER + JUMELER';

  @override
  String childSetupScreenFriendRowMessageSemanticLabel(Object name) {
    return 'Envoyer un message à $name';
  }

  @override
  String get childSetupScreenWaitingPillAskedLabel => 'Demandé';

  @override
  String get childSetupScreenMemberCountUnitLabel => 'MEMBRES';

  @override
  String childSetupScreenSeeAllLabel(Object count) {
    return 'Voir tout ($count)';
  }

  @override
  String childSetupScreenSeeAllSemanticLabel(Object count) {
    return 'Voir tout ($count)';
  }

  @override
  String get bubbleStyleScreenTitle => 'style de bulle.';

  @override
  String get bubbleStyleScreenSubtitle =>
      'la forme que prennent tes mots en arrivant';

  @override
  String get bubbleStyleScreenTailedLabel => 'À QUEUE';

  @override
  String get bubbleStyleScreenTailedDescription =>
      'une queue termine chaque série de messages ; les lignes au-dessus se resserrent en un seul bloc.';

  @override
  String get bubbleStyleScreenSoftLabel => 'DOUX';

  @override
  String get bubbleStyleScreenSoftDescription =>
      'pas de pointe. Une série ne tient que par ses coins intérieurs resserrés.';

  @override
  String get bubbleStyleScreenPillLabel => 'CAPSULE';

  @override
  String get bubbleStyleScreenPillDescription =>
      'des capsules parfaitement arrondies, identiques sur chaque ligne.';

  @override
  String get bubbleStyleScreenSlabLabel => 'BLOC';

  @override
  String get bubbleStyleScreenSlabDescription =>
      'épaules carrées : nettes, imprimées, délibérées.';

  @override
  String get bubbleStyleScreenActiveBadge => 'ACTIF';

  @override
  String get bubbleStyleScreenPreviewQuestion => 'alors ? ça donne quoi';

  @override
  String get bubbleStyleScreenPreviewReplyOne => 'mieux';

  @override
  String get bubbleStyleScreenPreviewReplyTwo => 'bien mieux';

  @override
  String get bubbleStyleScreenMediaTileVideoSemanticLabel => 'Vidéo';

  @override
  String get bubbleStyleScreenMediaTilePhotoSemanticLabel => 'Photo';

  @override
  String get incomingGroupCallScreenCallFullError =>
      'Cet appel est complet (6 personnes max)';

  @override
  String get incomingGroupCallScreenJoinFailedError =>
      'Impossible de rejoindre l\'appel';

  @override
  String get incomingGroupCallScreenDefaultRoomName => 'Appel de groupe';

  @override
  String get incomingGroupCallScreenDefaultStarterName => 'Quelqu\'un';

  @override
  String incomingGroupCallScreenStartedVideoCall(Object starter) {
    return '$starter a démarré un appel vidéo';
  }

  @override
  String incomingGroupCallScreenStartedVoiceCall(Object starter) {
    return '$starter a démarré un appel vocal';
  }

  @override
  String incomingGroupCallScreenAlreadyJoinedCount(Object count) {
    return '$count déjà connectés';
  }

  @override
  String get incomingGroupCallScreenDismissButton => 'Refuser';

  @override
  String get incomingGroupCallScreenJoinButton => 'Rejoindre';

  @override
  String incomingGroupCallScreenRemoveContactSheetChatsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conversations',
      one: '$count conversation',
    );
    return '$_temp0';
  }

  @override
  String incomingGroupCallScreenRemoveContactSheetMessagesCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '$count message',
    );
    return '$_temp0';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetLastMessageJustNow =>
      'Dernier message à l\'instant';

  @override
  String incomingGroupCallScreenRemoveContactSheetLastMessageHoursAgo(
    Object hours,
  ) {
    return 'Dernier message il y a ${hours}h';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetLastMessageYesterday =>
      'Dernier message hier';

  @override
  String incomingGroupCallScreenRemoveContactSheetLastMessageDaysAgo(
    Object days,
  ) {
    return 'Dernier message il y a $days jours';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetLastMessageAWhileAgo =>
      'Dernier message il y a un moment';

  @override
  String get incomingGroupCallScreenRemoveContactSheetTitleBadge => 'Reprendre';

  @override
  String incomingGroupCallScreenRemoveContactSheetHeadline(
    Object childName,
    Object contactName,
  ) {
    return 'Retirer $contactName à $childName ?';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetBodyWithChats =>
      'Ils ne pourront plus se contacter, et leur conversation disparaît avec.';

  @override
  String incomingGroupCallScreenRemoveContactSheetBodyWithoutChats(
    Object contactName,
  ) {
    return 'Ils ne pourront plus se contacter. $contactName n\'en saura rien.';
  }

  @override
  String incomingGroupCallScreenRemoveContactSheetDeletionSummary(
    Object chats,
    Object messages,
  ) {
    return '$chats · $messages seront supprimés';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetDeletionDetail =>
      'Supprimés pour les deux, photos et messages vocaux compris. C\'est irréversible.';

  @override
  String incomingGroupCallScreenRemoveContactSheetSharedRoomsHeadline(
    num count,
  ) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ils partagent aussi $count salons',
      one: 'Ils partagent aussi $count salon',
    );
    return '$_temp0';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetSharedRoomsNote =>
      'Elles restent. Retire la salle depuis la liste Salons ci-dessous si tu veux t\'en débarrasser.';

  @override
  String get incomingGroupCallScreenRemoveContactSheetChoiceTitleWithDelete =>
      'Retirer et supprimer';

  @override
  String incomingGroupCallScreenRemoveContactSheetChoiceSubWithChats(
    Object contactName,
    Object messages,
  ) {
    return 'Retire $contactName et efface $messages.';
  }

  @override
  String incomingGroupCallScreenRemoveContactSheetChoiceSubWithoutChats(
    Object contactName,
  ) {
    return 'Retire $contactName de la liste des autorisés.';
  }

  @override
  String get incomingGroupCallScreenRemoveContactSheetCancelSemanticLabel =>
      'Annuler';

  @override
  String get incomingGroupCallScreenRemoveContactSheetCancelButton => 'Annuler';

  @override
  String get groupCallBannerCallFullError =>
      'Cet appel est complet (6 personnes max)';

  @override
  String get groupCallBannerJoinFailedError =>
      'Impossible de rejoindre l\'appel';

  @override
  String get groupCallBannerUnknownParticipant => 'Quelqu\'un';

  @override
  String get groupCallBannerOngoingVideoCall => 'Appel vidéo en cours';

  @override
  String get groupCallBannerOngoingVoiceCall => 'Appel vocal en cours';

  @override
  String groupCallBannerParticipantsInCall(Object extra, Object names) {
    return '$names$extra dans l\'appel';
  }

  @override
  String get groupCallBannerJoinCallSemanticLabel => 'Rejoindre l\'appel';

  @override
  String get groupCallBannerJoinButtonLabel => 'Rejoindre';

  @override
  String get groupCallBannerJoinRoomSheetTitle => 'Rejoindre le salon';

  @override
  String groupCallBannerMemberCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count membres',
      one: '$count membre',
    );
    return '$_temp0';
  }

  @override
  String get groupCallBannerPasswordFieldLabel => 'Mot de passe';

  @override
  String get groupCallBannerPasswordHint => 'Phrase de passe';

  @override
  String get groupCallBannerJoinRoomButtonSemanticLabel => 'Rejoindre';

  @override
  String get groupCallBannerJoinRoomButtonLabel => 'Rejoindre';

  @override
  String get groupCallBannerCancelButtonSemanticLabel => 'Annuler';

  @override
  String get groupCallBannerCancelButtonLabel => 'Annuler';

  @override
  String get viewOnceViewerBadgeLabel => 'Vue unique';

  @override
  String get socialButtonDividerOr => 'ou';

  @override
  String get socialButtonGoogleContinue => 'Continuer avec Google';

  @override
  String get discoverListsPeopleTitle => 'Amis';

  @override
  String discoverListsPeopleCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '$count personne',
    );
    return '$_temp0';
  }

  @override
  String get discoverListsFilterHint => 'Rechercher des amis';

  @override
  String get discoverListsClearFilterSemanticLabel => 'Effacer le filtre';

  @override
  String get discoverListsNoOneYet => 'Encore personne';

  @override
  String discoverListsNoMatches(Object query) {
    return 'Personne ne correspond à « $query »';
  }

  @override
  String get discoverListsRoomsTitle => 'Salons';

  @override
  String discoverListsRoomsCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count salons',
      one: '$count salon',
    );
    return '$_temp0';
  }

  @override
  String get discoverListsFilterRoomsHint => 'Rechercher dans tes salons';

  @override
  String get discoverListsNoRoomsYet => 'Aucun salon pour l\'instant';

  @override
  String discoverListsNoRoomsMatch(Object query) {
    return 'Aucun salon ne correspond à « $query »';
  }

  @override
  String get discoverListsVoiceCallLabel => 'APPEL VOCAL';

  @override
  String get discoverListsVideoCallLabel => 'APPEL VIDÉO';

  @override
  String get approvalGateAlreadyAskedLabel => 'Déjà demandé';

  @override
  String get approvalGateAskGrownUpLabel => 'Demande à une grande personne';

  @override
  String approvalGateAlreadyAskedBody(Object what) {
    return 'Tu as déjà demandé si tu pouvais $what.';
  }

  @override
  String approvalGateNeedApprovalBody(Object what) {
    return 'Il faut qu\'une grande personne dise oui avant que tu puisses $what.';
  }

  @override
  String get approvalGateDisabledBody =>
      'Une grande personne a désactivé ça pour le moment.';

  @override
  String get approvalGateAlreadyAskedFooter =>
      'Ils vont recevoir un message à ce sujet. Repasse bientôt.';

  @override
  String get approvalGateWillNotifyFooter =>
      'On va les prévenir. Tu verras leur réponse ici dès qu\'ils répondront.';

  @override
  String get approvalGateTalkToThemFooter =>
      'Tu peux leur en parler si tu penses que ça devrait changer.';

  @override
  String get approvalGateAskButton => 'Demander';

  @override
  String get approvalGateNotNowButton => 'PAS MAINTENANT';

  @override
  String get approvalGateOkButton => 'OK';

  @override
  String get approvalGateWaitingPillLabel =>
      'En attente d\'une grande personne';

  @override
  String get reportSheetTitle => 'SIGNALEMENT';

  @override
  String get reportSheetSubtitle => 'dis-nous ce qui ne va pas.';

  @override
  String get reportSheetPrivacyNote =>
      'les signalements sont confidentiels, l\'autre personne n\'est pas prévenue.';

  @override
  String get reportSheetReasonSpamLabel => 'SPAM';

  @override
  String get reportSheetReasonSpamDescription =>
      'publicités non désirées ou messages répétés';

  @override
  String get reportSheetReasonHarassmentLabel => 'HARCÈLEMENT';

  @override
  String get reportSheetReasonHarassmentDescription =>
      's\'en prendre à quelqu\'un ou l\'intimider';

  @override
  String get reportSheetReasonImpersonationLabel => 'USURPATION D\'IDENTITÉ';

  @override
  String get reportSheetReasonImpersonationDescription =>
      'se faire passer pour quelqu\'un d\'autre';

  @override
  String get reportSheetReasonInappropriateLabel => 'INAPPROPRIÉ';

  @override
  String get reportSheetReasonInappropriateDescription =>
      'contenu sexuel, violent ou illégal';

  @override
  String get reportSheetReasonOtherLabel => 'AUTRE';

  @override
  String get reportSheetReasonOtherDescription => 'autre chose';

  @override
  String get reportSheetOtherNoteHint => 'qu\'est-ce qui s\'est passé ?';

  @override
  String get reportSheetSubmitSemanticLabel => 'Envoyer le signalement';

  @override
  String get reportSheetSubmitButton => 'ENVOYER';

  @override
  String get reportSheetUpdateRequiredTitle => 'Mise à jour requise';

  @override
  String get reportSheetUpdateAvailableTitle => 'Mise à jour disponible';

  @override
  String get reportSheetUpdateMandatoryBody =>
      'Cette version est trop ancienne pour continuer à fonctionner correctement. Mets à jour pour continuer.';

  @override
  String get reportSheetUpdateAvailableBody =>
      'Une nouvelle version de MonkeyHub est disponible.';

  @override
  String reportSheetUpdateVersionArrow(
    Object currentVersion,
    Object newVersion,
  ) {
    return 'v$currentVersion → v$newVersion';
  }

  @override
  String get reportSheetUpdateButtonTitle => 'Mettre à jour';

  @override
  String get reportSheetUpdateActionOpensTestflight => 'Ouvre TestFlight';

  @override
  String get reportSheetUpdateActionOpensAppStore => 'Ouvre l\'App Store';

  @override
  String get reportSheetUpdateActionOpensGooglePlay => 'Ouvre Google Play';

  @override
  String get reportSheetUpdateActionOpensDownloadPage =>
      'Ouvre la page de téléchargement';

  @override
  String get reportSheetUpdateActionReloads =>
      'Recharge avec la nouvelle version';

  @override
  String get reportSheetUpdateActionInstallsInApp =>
      'Installe sans quitter l’app';

  @override
  String get reportSheetUpdateActionRestarts => 'Installe et redémarre l’app';

  @override
  String reportSheetUpdateDownloading(int percent) {
    return 'Téléchargement de la mise à jour… $percent %';
  }

  @override
  String get reportSheetUpdateLaterSemanticLabel => 'Plus tard';

  @override
  String get reportSheetUpdateLaterButton => 'Plus tard';

  @override
  String get roomFilterBarAllChipLabel => 'Tous';

  @override
  String roomFilterBarChipCountSemanticLabel(num count, Object label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions',
      one: '$count discussion',
    );
    return '$label, $_temp0';
  }

  @override
  String composerReplyCardReplyingToLabel(Object name) {
    return 'Réponse à $name';
  }

  @override
  String get roomCardLockedBadge => 'Verrouillé';

  @override
  String get roomCardTimeAgoJustNow => 'à l\'instant';

  @override
  String roomCardTimeAgoSeconds(Object seconds) {
    return '${seconds}s';
  }

  @override
  String roomCardTimeAgoMinutes(Object minutes) {
    return '${minutes}min';
  }

  @override
  String roomCardTimeAgoHours(Object hours) {
    return '${hours}h';
  }

  @override
  String roomCardTimeAgoDays(Object days) {
    return '${days}j';
  }

  @override
  String roomCardTimeAgoWeeks(Object weeks) {
    return '${weeks}sem';
  }

  @override
  String roomCardStartedAgo(Object ago) {
    return 'Créé il y a $ago';
  }

  @override
  String roomCardMemberCount(Object count) {
    return '$count dedans';
  }

  @override
  String get roomCardMessagesFadeLabel => 'Messages éphémères';

  @override
  String get roomCardEnterLabel => '↗ Entrer';

  @override
  String get roomCardBlockedScreenTitle => 'BLOQUÉS';

  @override
  String get roomCardBlockedEmptyState => 'tu n\'as bloqué personne.';

  @override
  String get roomCardUnblockButton => 'DÉBLOQUER';

  @override
  String get attachmentMenuPhotoLabel => 'Photo';

  @override
  String get attachmentMenuVideoLabel => 'Vidéo';

  @override
  String get attachmentMenuCameraLabel => 'Caméra';

  @override
  String get attachmentMenuVoiceLabel => 'Voix';

  @override
  String get attachmentMenuFileLabel => 'Fichier';

  @override
  String get attachmentMenuConnectionRetrying => 'Nouvelle tentative…';

  @override
  String get attachmentMenuConnectionCantReachServer =>
      'Impossible de joindre le serveur · Touche pour réessayer';

  @override
  String get attachmentMenuConnectionReconnecting => 'Reconnexion…';

  @override
  String get attachmentMenuConnectionRetrySemanticLabel =>
      'Réessayer la connexion';

  @override
  String get roomGridTileEmptyLastMessage => 'calme pour l\'instant';

  @override
  String get roomGridTileMemberCountLabel => 'Dedans';

  @override
  String get roomGridTileThemeChipLabel => 'THÈME';

  @override
  String get bulkActionBarCancelLabel => 'Annuler';

  @override
  String get bulkActionBarSelectMessagesLabel => 'Sélectionne des messages';

  @override
  String bulkActionBarSelectedCountLabel(num count) {
    return '$count sélectionné(s)';
  }

  @override
  String get bulkActionBarForwardLabel => 'Transférer';

  @override
  String get bulkActionBarDeleteLabel => 'Supprimer';

  @override
  String get bulkActionBarJumpBackLabel => 'RETOUR';

  @override
  String bulkActionBarJumpBackLabelWithDepth(Object depth) {
    return 'RETOUR · $depth';
  }

  @override
  String get bulkActionBarJumpBackSemanticLabel =>
      'Retour à l\'endroit d\'où tu as sauté';

  @override
  String bulkActionBarJumpBackSemanticLabelWithDepth(Object depth) {
    return 'Retour à l\'endroit d\'où tu as sauté, $depth restants';
  }

  @override
  String get bulkActionBarBlockSheetNotNotifiedNote =>
      'Cette personne ne sera pas prévenue.';

  @override
  String get bulkActionBarBlockSheetFriendWarning =>
      'Tu es actuellement ami(e) avec cette personne. Bloquer met fin à cette amitié, donc pour renouer contact plus tard, tu devras lui envoyer une nouvelle demande d\'ami.';

  @override
  String get bulkActionBarBlockSheetStrangerWarning =>
      'Cette personne disparaîtra de tes recherches et ne pourra plus t\'envoyer de messages.';

  @override
  String get bulkActionBarBlockSheetHeaderLabel => 'Bloquer';

  @override
  String bulkActionBarBlockSheetTitle(Object name) {
    return 'Bloquer $name ?';
  }

  @override
  String bulkActionBarBlockSheetSharedRoomsHeadline(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tu partages $count salons avec cette personne',
      one: 'Tu partages $count salon avec cette personne',
    );
    return '$_temp0';
  }

  @override
  String get bulkActionBarBlockSheetSharedRoomsNote =>
      'Ces salons restent intacts. Tu peux quitter n\'importe lequel toi-même depuis les paramètres de chaque salon.';

  @override
  String get bulkActionBarBlockChoiceTileTitle => 'Bloquer';

  @override
  String get bulkActionBarBlockChoiceTileFriendSub =>
      'Supprime l\'amitié et bloque cette personne. L\'historique de discussion existant reste dans tes archives.';

  @override
  String get bulkActionBarBlockChoiceTileStrangerSub =>
      'Cette personne est masquée des recherches et ne peut pas te contacter.';

  @override
  String get bulkActionBarBlockDeleteDmTitle => 'Bloquer et supprimer le DM';

  @override
  String get bulkActionBarBlockDeleteDmSub =>
      'Efface aussi ton DM avec cette personne : tous les messages, réactions et fichiers médias disparaissent.';

  @override
  String get bulkActionBarBlockSheetCancelSemanticLabel => 'Annuler';

  @override
  String get bulkActionBarBlockSheetCancelLabel => 'Annuler';

  @override
  String get bulkActionBarFullScreenIntentDialogTitle =>
      'Afficher les appels sur l\'écran de verrouillage';

  @override
  String get bulkActionBarFullScreenIntentDialogBody =>
      'Pour sonner comme un vrai appel téléphonique quand ton écran est éteint, MonkeyHub a besoin que les « notifications plein écran » soient activées. L\'écran suivant t\'emmène directement au réglage.';

  @override
  String get bulkActionBarBatteryExemptionDialogTitle =>
      'Ne rate plus jamais un appel';

  @override
  String get bulkActionBarBatteryExemptionDialogBody =>
      'Certains téléphones mettent les applis en pause en arrière-plan pour économiser la batterie, ce qui peut empêcher tes appels entrants de sonner. Autorise MonkeyHub à fonctionner sans restriction pour que tes appels passent toujours.';

  @override
  String get bulkActionBarDialogNotNowButton => 'Pas maintenant';

  @override
  String get bulkActionBarDialogContinueButton => 'Continuer';

  @override
  String get reactionBubbleJumpToLatestLabel => 'DERNIER MESSAGE';

  @override
  String get reactionBubbleJumpToLatestSemanticLabel =>
      'Aller au dernier message';

  @override
  String get reactionBubblePickerTitle => 'Réagir';

  @override
  String get reactionBubbleNoRecentsPlaceholder => 'Pas encore de récents';

  @override
  String get reactionBubbleSearchHint => 'Rechercher un emoji';

  @override
  String get reactionBubbleSearchEmptyPlaceholder => 'Aucun résultat';

  @override
  String get reactionBubbleSearchBackSemanticLabel => 'Retour aux emojis';

  @override
  String get reactionBubblePasswordHint => 'mot de passe';

  @override
  String enterPublicRoomJoinWhat(Object roomName) {
    return 'rejoindre $roomName';
  }

  @override
  String get enterPublicRoomAskFailedMessage =>
      'Impossible de demander pour le moment. Réessaie';

  @override
  String get enterPublicRoomWrongPasswordMessage => 'mot de passe incorrect';

  @override
  String get enterPublicRoomJoinFailedMessage =>
      'impossible de rejoindre, réessaie';

  @override
  String get feedBoardTitle => 'AUJOURD’HUI';

  @override
  String feedBoardEditionLabel(Object number) {
    return 'N°$number';
  }

  @override
  String get feedBoardHighlightsLabel => 'Moments forts';

  @override
  String get feedBoardHighlightsEmpty => 'Rien de capturé aujourd’hui';

  @override
  String get feedBoardPuzzleLabel => 'L’ÉNIGME';

  @override
  String get feedBoardPuzzleEmpty => 'l’énigme du jour n’est pas encore prête';

  @override
  String get feedBoardStandingsLabel => 'Points de vie';

  @override
  String get feedBoardStandingsEmpty => 'Aucun point au tableau aujourd’hui';

  @override
  String get feedBoardActivityLabel => 'Activité';

  @override
  String get feedBoardActivityEmpty => 'calme pour l’instant aujourd’hui';

  @override
  String get feedBoardActivityNoFriends =>
      'Ajoute un ami et sa journée apparaîtra ici';

  @override
  String get feedBoardLoadFailed =>
      'Impossible de charger le tableau. Réessaie dans un instant';

  @override
  String get enterPublicRoomVisibilityPublicLabel => 'Public';

  @override
  String get enterPublicRoomVisibilityPrivateLabel => 'Privé';

  @override
  String get enterPublicRoomJoinedBadgeLabel => 'Rejoint';

  @override
  String enterPublicRoomEphemeralBadgeLabel(Object duration) {
    return 'Éphémère · $duration';
  }

  @override
  String enterPublicRoomEphemeralSecondsShort(Object seconds) {
    return '${seconds}s';
  }

  @override
  String enterPublicRoomEphemeralMinutesShort(Object minutes) {
    return '${minutes}min';
  }

  @override
  String enterPublicRoomEphemeralHoursShort(Object hours) {
    return '${hours}h';
  }

  @override
  String get roomBadgePublicTooltip =>
      'Tout le monde peut trouver ce salon et le rejoindre';

  @override
  String get roomBadgePrivateTooltip =>
      'Sur invitation seulement, invisible dans Découvre';

  @override
  String get roomBadgeLockedTooltip =>
      'Il te faut le mot de passe du salon pour entrer';

  @override
  String roomBadgeEphemeralTooltip(Object duration) {
    return 'Les messages disparaissent après $duration';
  }

  @override
  String get roomBadgeJoinedTooltip => 'Tu es déjà dans ce salon';

  @override
  String get roomInfoSheetDetailsLabel => 'LES DÉTAILS';

  @override
  String get roomInfoSheetNoDescription => 'Pas encore de description';

  @override
  String get roomInfoSheetCreatedLabel => 'Créé le';

  @override
  String get countBadgeShowPasswordTooltip => 'afficher le mot de passe';

  @override
  String get countBadgeHidePasswordTooltip => 'masquer le mot de passe';

  @override
  String get countBadgeProtectedLabel => 'PROTÉGÉ';

  @override
  String get countBadgeCaptureShieldActiveBody =>
      'un enregistrement d\'écran ou une recopie d\'écran est en cours.';

  @override
  String get countBadgeCaptureShieldReassurance =>
      'l\'enregistrement ne peut pas voir tes conversations.';

  @override
  String get linkOpenerCouldNotOpenLink => 'Impossible d\'ouvrir le lien';

  @override
  String get linkOpenerRecoveryBannerSemanticLabel =>
      'Configurer une phrase de récupération';

  @override
  String get linkOpenerRecoveryBannerMessage =>
      'Aucune phrase de récupération : tu risques de ne plus jamais pouvoir te reconnecter.';

  @override
  String get destinationsChatLabel => 'Chat';

  @override
  String get destinationsChatShort => 'CHAT';

  @override
  String get destinationsDiscoverLabel => 'Découvrir';

  @override
  String get destinationsDiscoverShort => 'TROUVER';

  @override
  String get destinationsFeedLabel => 'Fil';

  @override
  String get destinationsFeedShort => 'FIL';

  @override
  String get destinationsSettingsLabel => 'Réglages';

  @override
  String get destinationsSettingsShort => 'RÉG';

  @override
  String get familyRequestStageSenderGuardianLabel => 'en attente d\'un grand';

  @override
  String get familyRequestStageRecipientLabel => 'en attente de sa réponse';

  @override
  String get roomContentTabLabelMedia => 'Médias';

  @override
  String get roomContentTabLabelFiles => 'Fichiers';

  @override
  String get roomContentTabLabelVoice => 'Vocal';

  @override
  String get roomContentTabLabelLinks => 'Liens';

  @override
  String get roomContentTabLabelSaved => 'Enregistrés';

  @override
  String get roomContentTabHeaderMedia => 'Médias';

  @override
  String get roomContentTabHeaderFiles => 'Fichiers';

  @override
  String get roomContentTabHeaderVoice => 'Vocal';

  @override
  String get roomContentTabHeaderLinks => 'Liens';

  @override
  String get roomContentTabHeaderSaved => 'Enregistrés';

  @override
  String get roomFacetLabelDms => 'MP';

  @override
  String get roomFacetLabelGroups => 'groupes';

  @override
  String get roomFacetLabelPublic => 'public';

  @override
  String get roomFacetLabelPrivate => 'privé';

  @override
  String get roomFacetLabelSecret => 'secret';

  @override
  String get roomFacetLabelLocked => 'verrouillé';

  @override
  String get roomFacetLabelUnread => 'non lus';

  @override
  String get roomFacetLabelMentions => 'mentions';

  @override
  String get settingsScreenTitle => 'RÉGLAGES';

  @override
  String get settingsScreenTagline => 'style. ambiance. toi.';

  @override
  String get settingsScreenAccountHintChild =>
      'profil · confidentialité · mes grands';

  @override
  String get settingsScreenAccountHintAdult =>
      'profil · famille · comptes liés · confidentialité';

  @override
  String get settingsScreenSectionAppearance => 'APPARENCE';

  @override
  String get settingsScreenSectionChat => 'CHAT';

  @override
  String get settingsScreenSectionCompanions => 'COMPAGNONS';

  @override
  String get settingsScreenSectionGeneral => 'GÉNÉRAL';

  @override
  String get settingsScreenCheckForUpdatesLabel => 'VÉRIFIER LES MISES À JOUR';

  @override
  String get settingsScreenUpdateAvailableValue => 'MISE À JOUR DISPONIBLE';

  @override
  String get settingsScreenUpdateUpToDateSnackbar =>
      'Vous avez la dernière version.';

  @override
  String get settingsScreenUpdateUnsupportedSnackbar =>
      'Impossible de vérifier les mises à jour sur cette version.';

  @override
  String get settingsScreenUpdateErrorSnackbar =>
      'Impossible de vérifier les mises à jour. Réessayez plus tard.';

  @override
  String get settingsScreenSectionNotifications => 'NOTIFICATIONS';

  @override
  String get reportProblemRowLabel => 'Signaler un problème';

  @override
  String get reportProblemRowValue => 'Envoyez-nous les détails';

  @override
  String get reportProblemIntro =>
      'Dites-nous ce qui n’a pas fonctionné. Les informations sur votre app et votre appareil sont incluses automatiquement, ainsi qu’un journal technique de ce que faisait l’app. C’est ce qui nous aide à trouver la cause.';

  @override
  String get reportProblemDescribeLabel => 'Ce qui s’est passé';

  @override
  String get reportProblemDescribeHint =>
      'L’écran scintille, les boutons ne répondent pas';

  @override
  String get reportProblemScreenshotsLabel => 'Captures d’écran';

  @override
  String get reportProblemAddScreenshot => 'Ajouter une capture';

  @override
  String get reportProblemDetailsLabel => 'Vos informations';

  @override
  String get reportProblemCopyDetails => 'Copier les informations';

  @override
  String get reportProblemCopied => 'Copié';

  @override
  String get reportProblemSend => 'Envoyer le signalement';

  @override
  String get reportProblemSent => 'Signalement envoyé. Merci !';

  @override
  String get reportProblemSendFailed =>
      'Impossible d’envoyer le signalement. Vérifiez votre connexion et réessayez.';

  @override
  String get reportProblemTooMany =>
      'Vous venez d’envoyer beaucoup de signalements. Réessayez un peu plus tard.';

  @override
  String get reportProblemShakeTitle => 'Signaler un problème ?';

  @override
  String get reportProblemShakeBody =>
      'Vous avez secoué votre téléphone. Ouvrir l’écran de signalement ?';

  @override
  String get reportProblemShakeOpen => 'Signaler';

  @override
  String get reportProblemShakeDismiss => 'Pas maintenant';

  @override
  String get settingsCallDeliveryLockScreenLabel =>
      'Appels sur l\'écran de verrouillage';

  @override
  String get settingsCallDeliveryBackgroundLabel => 'Activité en arrière-plan';

  @override
  String get settingsCallDeliveryStatusOff => 'Appuyez pour autoriser';

  @override
  String get settingsScreenRowTheme => 'THÈME';

  @override
  String get settingsScreenRowAppLogo => 'LOGO APPLI';

  @override
  String get settingsScreenRowGlass => 'VERRE';

  @override
  String get settingsScreenRowChatList => 'LISTE DE CHATS';

  @override
  String get settingsScreenRowNavigation => 'NAVIGATION';

  @override
  String get settingsScreenRowChatStyle => 'STYLE DE CHAT';

  @override
  String get settingsScreenRowBubbleStyle => 'STYLE DE BULLE';

  @override
  String get settingsScreenRowReplyStyle => 'STYLE DE RÉPONSE';

  @override
  String get settingsScreenValueScrollList => 'Vue en liste';

  @override
  String get settingsScreenValueGridSheet => 'Vue en grille';

  @override
  String get settingsScreenValueRadialOrb => 'Orbe radial';

  @override
  String get settingsScreenValueBottomPill => 'Capsule du bas';

  @override
  String get settingsScreenValueCustom => 'Personnalisé';

  @override
  String settingsScreenValueEdited(Object name) {
    return '$name · modifié';
  }

  @override
  String get settingsScreenValueClassic => 'Classique';

  @override
  String get settingsScreenValueCompact => 'Compact';

  @override
  String get settingsScreenValueBubbleTailed => 'À queue';

  @override
  String get settingsScreenValueBubbleSoft => 'Doux';

  @override
  String get settingsScreenValueBubblePill => 'Capsule';

  @override
  String get settingsScreenValueBubbleSlab => 'Bloc';

  @override
  String get settingsScreenValueReplyPhantomEcho => 'Écho Fantôme';

  @override
  String get settingsScreenValueReplyStickyNote => 'Note Adhésive';

  @override
  String get settingsScreenValueReplyComicTail => 'Queue BD';

  @override
  String get settingsScreenValueLogoAuto => 'Auto';

  @override
  String get settingsScreenValueLogoManual => 'Manuel';

  @override
  String get settingsScreenShowLinkUrlsLabel => 'AFFICHER LES URL';

  @override
  String get settingsScreenLinksUrlsOnBody =>
      'les URL brutes apparaissent à côté de la carte d\'aperçu';

  @override
  String get settingsScreenLinksUrlsOffBody =>
      'aperçu seulement : bulles plus épurées, appuie pour ouvrir';

  @override
  String get settingsScreenMenuBarLabel => 'ICÔNE DE LA BARRE DES MENUS';

  @override
  String get settingsScreenMenuBarOnBody =>
      'MonkeyHub reste dans la barre des menus avec son compteur de non-lus. Cliquez pour afficher la fenêtre';

  @override
  String get settingsScreenMenuBarOffBody =>
      'actuellement désactivé. L’icône du Dock est le seul moyen de retrouver une fenêtre masquée';

  @override
  String get settingsScreenSectionCalls => 'APPELS';

  @override
  String get settingsScreenRowVideoQuality => 'Qualité vidéo';

  @override
  String get settingsScreenValueVideoQualityAuto => 'Auto';

  @override
  String get settingsScreenValueVideoQuality1080p => '1080p';

  @override
  String get settingsScreenValueVideoQuality4k => '4K';

  @override
  String get settingsScreenShowNetworkStatsLabel =>
      'AFFICHER LES STATS D\'APPEL';

  @override
  String get settingsScreenShowNetworkStatsBody =>
      'résolution, débit, ping et perte de paquets en direct pendant les appels';

  @override
  String get videoQualityScreenTitle => 'Qualité vidéo';

  @override
  String get videoQualityScreenSubtitle =>
      'Choisis une résolution maximale pour la vidéo sortante';

  @override
  String get videoQualityScreenAutoSubtitle =>
      'S\'adapte automatiquement à ta connexion';

  @override
  String get videoQualityScreenHd1080Subtitle =>
      'Full HD : plus net, utilise plus de données';

  @override
  String get videoQualityScreenUhd4kSubtitle =>
      'Ultra HD : idéal avec une connexion solide';

  @override
  String get videoQualityScreenFootnote =>
      'La résolution réelle dépend des caméras des deux appareils et des conditions du réseau.';

  @override
  String get callScreenControlOptions => 'Plus';

  @override
  String get callScreenStatsRttLabel => 'RTT';

  @override
  String get callScreenStatsJitterLabel => 'Gigue';

  @override
  String get callScreenStatsLossLabel => 'Perte';

  @override
  String get callScreenSwapPreviewSemanticLabel =>
      'Changer la vue de la caméra';

  @override
  String get callOptionsSheetTitle => 'Options d\'appel';

  @override
  String get settingsScreenPushNotificationsLabel => 'NOTIFICATIONS PUSH';

  @override
  String get settingsScreenPushOnBody =>
      'te prévient pour les nouveaux messages et demandes';

  @override
  String get settingsScreenPushOffBody =>
      'silencieux. Tu ne verras les choses qu\'en ouvrant l\'appli';

  @override
  String get settingsScreenGameRemindersLabel => 'RAPPEL QUOTIDIEN DES JEUX';

  @override
  String get settingsScreenGameRemindersOnBody =>
      'un rappel à midi, seulement si tu n’as pas joué';

  @override
  String get settingsScreenGameRemindersOffBody =>
      'aucun rappel. Les jeux sont là quand tu passes';

  @override
  String get authErrorUsernameTaken => 'Ce nom d\'utilisateur est déjà pris.';

  @override
  String get authErrorUsernameReserved =>
      'Ce nom d\'utilisateur n\'est pas disponible. Choisissez-en un autre.';

  @override
  String get authErrorDisplayNameReserved =>
      'Ce nom n\'est pas disponible. Choisissez-en un autre.';

  @override
  String get authErrorUserNotFound =>
      'Aucun compte avec ce nom d\'utilisateur.';

  @override
  String get authErrorWrongPassword => 'Mot de passe incorrect.';

  @override
  String get authErrorInvalidRecoveryKey =>
      'Ce nom d\'utilisateur et cette phrase de récupération ne correspondent pas.';

  @override
  String get authErrorTooManyAttempts =>
      'Trop de tentatives. Attends 15 minutes et réessaie.';

  @override
  String get authErrorChildMustPair =>
      'C\'est un compte enfant. Demande un code d\'appairage à un grand.';

  @override
  String get authErrorPairingCodeExpired =>
      'Ce code a expiré. Demandes-en un nouveau.';

  @override
  String get authErrorPairingCodeInvalid =>
      'Ce code n\'a pas fonctionné. Il a peut-être déjà été utilisé.';

  @override
  String get authErrorUseSocialSignIn =>
      'Ce compte se connecte avec Apple ou Google. Utilise les boutons ci-dessous.';

  @override
  String get authErrorSocialTokenInvalid =>
      'Cette connexion n\'a pas fonctionné. Réessaie.';

  @override
  String get authErrorSocialNonceMismatch =>
      'La connexion n’a pas abouti. Réessaie.';

  @override
  String get authErrorSocialMisconfig =>
      'La connexion n’est pas encore configurée de notre côté. Réessaie plus tard.';

  @override
  String get authErrorSocialLinkedToOtherAccount =>
      'Ce compte Apple ou Google est déjà lié à un autre compte MonkeyHub.';

  @override
  String get authErrorSocialAlreadyLinked => 'C’est déjà lié à ce compte.';

  @override
  String get authErrorSocialNotLinked => 'Ce n’est pas lié à ce compte.';

  @override
  String get authErrorSocialLastCredential =>
      'C’est le seul moyen d’accéder à ce compte. Définis d’abord un mot de passe.';

  @override
  String get authErrorUsernameInvalid =>
      'Utilise de 1 à 32 lettres, chiffres ou tirets bas, sans espaces.';

  @override
  String get authErrorUsernameChangedRecently =>
      'Tu as changé de nom d’utilisateur récemment. Tu pourras le changer à nouveau 30 jours après le dernier changement.';

  @override
  String get authErrorInboxHandleLocked =>
      'Ce compte reçoit les signalements de problèmes de tout le monde, son nom d’utilisateur est donc fixe.';

  @override
  String get glassKnobLabelFrost => 'Givre';

  @override
  String get glassKnobHintFrost =>
      'La quantité de blanc posée sur le verre. Baisse pour plus de transparence';

  @override
  String get glassKnobLabelBlur => 'Flou';

  @override
  String get glassKnobHintBlur =>
      'Givré en haut de la plage, verre clair en bas';

  @override
  String get glassKnobLabelSaturation => 'Bavure de couleur';

  @override
  String get glassKnobHintSaturation =>
      'La part de couleur qui survit au flou. Au-delà de 2, ça postérise';

  @override
  String get glassKnobLabelRimOpacity => 'Bordure';

  @override
  String get glassKnobHintRimOpacity =>
      'Luminosité du bord du verre. Zéro pour une surface sans bordure';

  @override
  String get glassKnobLabelRimWidth => 'Largeur de bordure';

  @override
  String get glassKnobHintRimWidth => 'L’épaisseur de ce contour';

  @override
  String get glassKnobLabelShadowOpacity => 'Ombre';

  @override
  String get glassKnobHintShadowOpacity =>
      'À quelle hauteur la surface flotte au-dessus de ce qu’il y a derrière elle';

  @override
  String get glassKnobLabelShadowBlur => 'Étalement de l’ombre';

  @override
  String get glassKnobHintShadowBlur => 'Douce et large, ou serrée et dure';

  @override
  String get glassKnobLabelShadowY => 'Décalage de l’ombre';

  @override
  String get glassKnobHintShadowY => 'Jusqu’où l’ombre tombe sous la surface';

  @override
  String get glassKnobLabelBarMargin => 'Marge latérale';

  @override
  String get glassKnobHintBarMargin =>
      'L’espace entre la barre et le bord de l’écran';

  @override
  String get glassKnobLabelBarBottom => 'Marge basse';

  @override
  String get glassKnobHintBarBottom =>
      'À quelle hauteur la barre flotte au-dessus du bas de l’écran';

  @override
  String get glassKnobLabelShellPadH => 'Marge des bords';

  @override
  String get glassKnobHintShellPadH =>
      'Du bord de la barre jusqu’à la première pastille. Reste petit, sinon les extrémités semblent esseulées';

  @override
  String get glassKnobLabelShellPadV => 'Marge du haut';

  @override
  String get glassKnobHintShellPadV =>
      'Du bord de la barre jusqu’au haut de la pastille';

  @override
  String get glassKnobLabelIndicatorInset => 'Retrait de la pastille';

  @override
  String get glassKnobHintIndicatorInset =>
      'De combien la pastille de sélection s’enfonce dans son emplacement';

  @override
  String get glassKnobLabelSegmentPadV => 'Marge de rangée';

  @override
  String get glassKnobHintSegmentPadV =>
      'L’espace au-dessus et en dessous de l’icône et de son étiquette';

  @override
  String get glassKnobLabelIconLabelGap => 'Espace icône';

  @override
  String get glassKnobHintIconLabelGap =>
      'L\'espace entre une icône et le mot en dessous';

  @override
  String get glassKnobLabelIconSize => 'Taille icône';

  @override
  String get glassKnobLabelLabelSize => 'Taille libellé';

  @override
  String get languageOptionSpanish => 'ESPAÑOL';

  @override
  String get languageValueSpanish => 'Español';

  @override
  String get languageOptionFrench => 'FRANÇAIS';

  @override
  String get languageValueFrench => 'Français';

  @override
  String get languageOptionPortuguese => 'PORTUGUÊS (PORTUGAL)';

  @override
  String get languageValuePortuguese => 'Português (Portugal)';

  @override
  String get languageOptionSwedish => 'SVENSKA';

  @override
  String get languageValueSwedish => 'Svenska';

  @override
  String get languageOptionPortugueseBrazil => 'PORTUGUÊS (BRASIL)';

  @override
  String get languageValuePortugueseBrazil => 'Português (Brasil)';

  @override
  String get languageOptionArabic => 'العربية';

  @override
  String get languageValueArabic => 'العربية';

  @override
  String get languageOptionChinese => '简体中文';

  @override
  String get languageValueChinese => '简体中文';

  @override
  String get languageOptionHindi => 'हिन्दी';

  @override
  String get languageValueHindi => 'हिन्दी';

  @override
  String get languageOptionKorean => '한국어';

  @override
  String get languageValueKorean => '한국어';

  @override
  String get languageOptionJapanese => '日本語';

  @override
  String get languageValueJapanese => '日本語';

  @override
  String get settingsScreenRowMotion => 'MOUVEMENT';

  @override
  String get settingsScreenValueMotionFull => 'Complet';

  @override
  String get settingsScreenValueMotionCalm => 'Calme';

  @override
  String get settingsScreenValueMotionSystemFull =>
      'Comme l’appareil · Complet';

  @override
  String get settingsScreenValueMotionSystemCalm => 'Comme l’appareil · Calme';

  @override
  String get motionScreenTitle => 'mouvement.';

  @override
  String get motionScreenSubtitle => 'à quel point l’app bouge';

  @override
  String get motionScreenSystemLabel => 'COMME L’APPAREIL';

  @override
  String get motionScreenSystemSubtitleFull =>
      'ton appareil autorise l’animation en ce moment';

  @override
  String get motionScreenSystemSubtitleCalm =>
      'ton appareil demande moins de mouvement en ce moment';

  @override
  String get motionScreenFullLabel => 'COMPLET';

  @override
  String get motionScreenFullSubtitle => 'chaque dérive, lueur et fioriture';

  @override
  String get motionScreenCalmLabel => 'CALME';

  @override
  String get motionScreenCalmSubtitle =>
      'le décor s’immobilise, rien d’autre ne change';

  @override
  String get momentRailCaptureLabel => 'Capturer';

  @override
  String get momentRailYouLabel => 'Toi';

  @override
  String momentRailCardSemanticLabel(Object author, Object caption) {
    return '$author : $caption';
  }

  @override
  String momentRailPersonCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments forts',
      one: '1 moment fort',
    );
    return '$_temp0';
  }

  @override
  String momentRailPersonNewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouveaux',
      one: '1 nouveau',
    );
    return '$_temp0';
  }

  @override
  String get momentRailAddHighlight => 'Ajouter un moment fort';

  @override
  String get momentTagFate => 'Destin';

  @override
  String get momentTagJinx => 'Poisse';

  @override
  String get momentTagLuck => 'Chance';

  @override
  String get momentTagCalledIt => 'Je l’avais dit';

  @override
  String get momentTagNpc => 'PNJ';

  @override
  String get momentTagFateHint => 'Quelles sont les chances';

  @override
  String get momentTagJinxHint => 'Tu l’as bien cherché';

  @override
  String get momentTagLuckHint => 'Ça a tourné en ta faveur';

  @override
  String get momentTagCalledItHint => 'Tu l’avais vu venir';

  @override
  String get momentTagNpcHint => 'Cerveau éteint';

  @override
  String get momentComposerTitle => 'Nouveau moment';

  @override
  String get momentComposerCaptionHint => 'Raconte';

  @override
  String get momentComposerTagPrompt => 'un point gagné ? ajoute-le';

  @override
  String get momentComposerCapture => 'Appareil photo';

  @override
  String get momentComposerLibrary => 'Galerie';

  @override
  String get momentComposerRemovePhoto => 'Retirer la photo';

  @override
  String get momentComposerPost => 'Publier';

  @override
  String get momentComposerErrorDailyCap =>
      'Ça fait cinq aujourd’hui. Gardes-en pour demain';

  @override
  String get momentComposerErrorNotAllowed =>
      'Un tuteur a désactivé le partage de photos';

  @override
  String get momentComposerErrorTooLong => 'C’est un peu long. Raccourcis';

  @override
  String get momentComposerErrorEmpty => 'Ajoute une photo ou quelques mots';

  @override
  String get momentComposerErrorGeneric => 'Publication impossible. Réessaie';

  @override
  String get momentViewerDelete => 'Supprimer';

  @override
  String get momentViewerDeleteConfirmHeadline => 'Supprimer ça ?';

  @override
  String get momentViewerDeleteConfirmBody =>
      'Ça disparaît du tableau de tout le monde et de tes archives, définitivement';

  @override
  String get momentViewerDeleteFailed => 'Suppression impossible. Réessaie';

  @override
  String momentActivityPostedHighlight(Object who) {
    return '$who a publié un moment';
  }

  @override
  String momentActivityScored(Object name, Object tag) {
    return '$name a marqué un point : $tag';
  }

  @override
  String get momentActivityJustNow => 'à l’instant';

  @override
  String momentActivityMinutesAgo(Object count) {
    return '${count}min';
  }

  @override
  String momentActivityHoursAgo(Object count) {
    return '${count}h';
  }

  @override
  String get puzzleScreenTitle => 'l’énigme.';

  @override
  String get puzzleScreenSubtitle => 'Quatre symboles, six essais';

  @override
  String get puzzleSubmit => 'Deviner';

  @override
  String get puzzleBackspace => 'Effacer le dernier symbole';

  @override
  String puzzleSymbolSemanticLabel(Object number) {
    return 'Symbole $number';
  }

  @override
  String puzzleSolvedTitle(Object count) {
    return 'Résolu en $count';
  }

  @override
  String get puzzleFailedTitle => 'Plus d’essais';

  @override
  String get puzzleAnswerWas => 'Le code était';

  @override
  String get puzzleShare => 'Copier le résultat';

  @override
  String get puzzleShareCopied => 'Copié. Envoie-le à un ami';

  @override
  String puzzleShareHeader(Object edition, Object score) {
    return 'MonkeyHub №$edition $score/6';
  }

  @override
  String get puzzleErrorAlreadySolved =>
      'Tu as déjà résolu celle d’aujourd’hui';

  @override
  String get puzzleErrorOutOfGuesses => 'Plus d’essais aujourd’hui';

  @override
  String get puzzleErrorGeneric => 'Envoi impossible. Réessaie';

  @override
  String get puzzleGuessWaiting =>
      'Pas de connexion. Ton essai est gardé et partira dès ton retour';

  @override
  String get gameSubmitWaiting =>
      'Pas de connexion. Ta grille finie est gardée et partira dès ton retour';

  @override
  String get puzzleScoreboardLabel => 'Scores du jour';

  @override
  String get puzzleScoreboardEmpty => 'Personne n’a encore terminé aujourd’hui';

  @override
  String get puzzleTilePlay => 'joue l’énigme du jour';

  @override
  String puzzleTileInProgress(Object count) {
    return '$count restants';
  }

  @override
  String puzzleTileRank(Object rank, Object total) {
    return '#$rank sur $total';
  }

  @override
  String get profileVisibilityScreenSectionFeed => 'FIL';

  @override
  String get profileVisibilityScreenFeedLabel => 'mes moments forts';

  @override
  String get profileVisibilityScreenFeedDesc =>
      'si les photos et vidéos que tu publies apparaissent sur les tableaux de tes amis ce jour-là';

  @override
  String get profileVisibilityScreenPuzzleLabel => 'mon score à l’énigme';

  @override
  String get profileVisibilityScreenPuzzleDesc =>
      'si tes amis voient comment tu t’en es sorti à l’énigme du jour';

  @override
  String get profileVisibilityScreenPointsPastLabel => 'mon passé';

  @override
  String get profileVisibilityScreenPointsPastDesc =>
      'aujourd’hui est toujours partagé avec tes amis. Ceci ouvre tout ce qui précède';

  @override
  String get momentComposerVideo => 'Vidéo';

  @override
  String get momentComposerErrorTooBig =>
      'Cette vidéo est trop lourde. 20 Mo maximum';

  @override
  String get momentActivityPostedHighlightSelf => 'Tu as publié un moment';

  @override
  String momentActivityScoredSelf(Object tag) {
    return 'Tu as marqué un point : $tag';
  }

  @override
  String momentActivityGameSolved(String game, String name) {
    return '$name a résolu $game';
  }

  @override
  String momentActivityGameSolvedSelf(String game) {
    return 'Tu as résolu $game';
  }

  @override
  String momentActivityGameMissed(String game, String name) {
    return '$name n\'a pas résolu $game';
  }

  @override
  String momentActivityGameMissedSelf(String game) {
    return 'Tu n\'as pas résolu $game';
  }

  @override
  String momentActivityCodeSolved(String name) {
    return '$name a percé le code';
  }

  @override
  String get momentActivityCodeSolvedSelf => 'Tu as percé le code';

  @override
  String momentActivityCodeMissed(String name) {
    return '$name n\'a pas percé le code';
  }

  @override
  String get momentActivityCodeMissedSelf => 'Tu n\'as pas percé le code';

  @override
  String pointLineSelf(Object tag) {
    return 'Toi · $tag';
  }

  @override
  String pointLineOther(Object name, Object tag) {
    return '$name · $tag';
  }

  @override
  String get pointComposerTitle => 'Qu’est-ce qui s’est passé ?';

  @override
  String get pointComposerNoteHint => 'Choisis-en une puis raconte';

  @override
  String get pointComposerAdd => 'Ajouter un point';

  @override
  String get pointComposerAddPhoto => 'ajouter une photo';

  @override
  String get pointsBoardAdd => 'Ajouter un point';

  @override
  String get pointsExplainerOpen => 'C’est quoi ?';

  @override
  String get pointsExplainerTitle => 'Le jeu des points';

  @override
  String get pointsExplainerIntro =>
      'Une blague qui dure, avec un score. Quand il t’arrive quelque chose (bien, mal ou juste bizarre), tu le notes et ça reste au tableau pour la journée.';

  @override
  String get pointsExplainerRuleHonour =>
      'Tu t’attribues tes propres points. Personne ne vérifie : c’est tout l’intérêt, et tes amis te le diront si tu exagères.';

  @override
  String get pointsExplainerRuleToday =>
      'Les points repartent à zéro chaque jour. Le tableau montre aujourd’hui ; ton historique reste à toi.';

  @override
  String get pointsExplainerRuleCap =>
      'Cinq d’un même type par jour, pour que personne ne transforme le tableau en n’importe quoi.';

  @override
  String get pointsExplainerGotIt => 'Compris';

  @override
  String get momentTagFateExample =>
      'Je suis tombé sur mon dentiste à l’étranger';

  @override
  String get momentTagJinxExample =>
      'J’ai lavé la voiture, il a plu à seize heures';

  @override
  String get momentTagLuckExample => 'J’ai eu le train à deux secondes près';

  @override
  String get momentTagCalledItExample =>
      'J’avais dit que la suite ferait un flop, elle a floppé';

  @override
  String get momentTagNpcExample => 'J’ai dit ‘vous aussi’ au serveur';

  @override
  String feedBoardEditionHint(Object number) {
    return 'Jour $number du fil';
  }

  @override
  String get feedBoardHighlightsHint =>
      'photos et vidéos qui valent le coup d’œil';

  @override
  String get profileVisibilityScreenPointsLabel => 'mes points';

  @override
  String get profileVisibilityScreenPointsDesc =>
      'si les points que tu notes apparaissent sur les tableaux de tes amis';

  @override
  String get momentComposerEditPhoto => 'Modifier le cadrage';

  @override
  String get archiveScreenTitle => 'Tes archives';

  @override
  String get archiveScreenEnd => 'C’est tout';

  @override
  String get archiveScreenEmptyTitle => 'Rien de gardé pour l’instant';

  @override
  String get archiveScreenEmptyBody =>
      'Les moments quittent les tableaux de tes amis après un jour, mais ils restent ici pour toi.';

  @override
  String get archiveScreenEmptyFriendTitle => 'Rien ici';

  @override
  String get archiveScreenEmptyFriendBody =>
      'Cette personne n’a encore rien publié que tu puisses voir.';

  @override
  String get archiveScreenPrivateTitle => 'Son passé est privé';

  @override
  String get archiveScreenPrivateBody =>
      'Tu peux toujours voir ce qu’elle publie aujourd’hui.';

  @override
  String get archiveScreenNotFriendTitle => 'Vous n’êtes pas amis';

  @override
  String get archiveScreenNotFriendBody =>
      'Tu ne peux remonter que les journées d’un ami.';

  @override
  String get archiveScreenErrorTitle => 'Chargement impossible';

  @override
  String get archiveScreenErrorBody => 'Vérifie ta connexion et réessaie.';

  @override
  String get feedBoardOpenArchive => 'Archives';

  @override
  String get feedBoardGamesLabel => 'Jeux';

  @override
  String get feedBoardGamesOpen => 'Classement';

  @override
  String get gamesScreenTitle => 'les jeux.';

  @override
  String get gamesScreenSubtitle =>
      'quatre grilles par jour, les mêmes pour tout le monde';

  @override
  String gamesRemaining(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il en reste $count aujourd\'hui',
      one: 'il en reste un aujourd\'hui',
      zero: 'tout est fait aujourd\'hui',
    );
    return '$_temp0';
  }

  @override
  String get gamesLoadFailed => 'Impossible de charger les jeux du jour';

  @override
  String get gamesRetry => 'Réessayer';

  @override
  String get gameQueensName => 'Reines';

  @override
  String get gameQueensRule =>
      'Une couronne par ligne, colonne et couleur, jamais adjacentes';

  @override
  String get gameTangoName => 'Tango';

  @override
  String get gameTangoRule =>
      'trois soleils, trois lunes, jamais trois à la suite';

  @override
  String get gameZipName => 'Zip';

  @override
  String get gameZipRule =>
      'une ligne qui passe par toutes les cases, les nombres dans l’ordre';

  @override
  String get gameSudokuName => 'Mini sudoku';

  @override
  String get gameSudokuRule => 'de 1 à 6 une fois par ligne, colonne et bloc';

  @override
  String get gameCodeName => 'Le code';

  @override
  String get gameStatusUnplayed => 'Pas joué';

  @override
  String get gameStatusUnfinished => 'En cours';

  @override
  String get gameStatusGaveUp => 'Abandonné';

  @override
  String gameRankBadge(Object rank) {
    return '#$rank';
  }

  @override
  String get gamePause => 'Pause';

  @override
  String get gameResume => 'Reprendre';

  @override
  String get gamePausedTitle => 'En pause';

  @override
  String get gamePausedBody => 'Le chrono est arrêté et la grille masquée';

  @override
  String get gameUndo => 'Annuler';

  @override
  String get gameClear => 'effacer';

  @override
  String get gameHint => 'Indice';

  @override
  String get gameNotes => 'notes';

  @override
  String get gameErase => 'gomme';

  @override
  String get gameAutoCross => 'Croix auto';

  @override
  String get gameGiveUp => 'Abandonner';

  @override
  String get gameGiveUpTitle => 'Afficher la solution ?';

  @override
  String get gameGiveUpBody =>
      'La grille du jour se ferme et sera comptée comme non résolue.';

  @override
  String get gameGiveUpCancel => 'Continuer';

  @override
  String get gameGiveUpConfirm => 'Afficher';

  @override
  String gameSolvedTitle(Object time) {
    return 'Résolu en $time';
  }

  @override
  String get gameGaveUpTitle => 'La solution du jour';

  @override
  String get gameFirstInToday => 'Premier aujourd\'hui';

  @override
  String gameRankLine(Object place, Object total) {
    return '$place sur $total pour l\'instant';
  }

  @override
  String gameMistakeCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count erreurs',
      one: '1 erreur',
    );
    return '$_temp0';
  }

  @override
  String gameHintCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count indices',
      one: '1 indice',
    );
    return '$_temp0';
  }

  @override
  String get gameStandingsLabel => 'Temps du jour';

  @override
  String get gameStandingsEmpty => 'Personne ne l\'a encore terminé';

  @override
  String get gameShare => 'Copier le résultat';

  @override
  String get gameShareCopied => 'Copié. Colle-le à un ami';

  @override
  String gameShareLine(Object name, Object number, Object time) {
    return 'MonkeyHub $name №$number · $time';
  }

  @override
  String get gameBackToHub => 'Tous les jeux';

  @override
  String get gameElapsedSemantic => 'Temps écoulé';

  @override
  String get gameErrorNotSolved => 'Cette grille n\'est pas encore terminée';

  @override
  String get gameErrorAlreadyFinished => 'Tu as déjà terminé celui du jour';

  @override
  String get gameErrorNoHint => 'Pas d\'indice pour celui-ci';

  @override
  String get gameHintWrong =>
      'Celle-ci était fausse, alors elle a été effacée.';

  @override
  String get gameHintWrongMore =>
      'Il reste d’autres erreurs. Redemande quand tu es prêt.';

  @override
  String get gameHintWrongLast =>
      'Tout le reste de ce que tu as placé est juste.';

  @override
  String get gameHintReveal =>
      'Aucune règle ne fixe encore une case à elle seule, alors en voici une.';

  @override
  String get gameHintQueensRegion =>
      'Il ne reste qu’une place pour une couronne dans cette couleur.';

  @override
  String get gameHintQueensRow =>
      'Il ne reste qu’une place pour une couronne dans cette ligne.';

  @override
  String get gameHintQueensCol =>
      'Il ne reste qu’une place pour une couronne dans cette colonne.';

  @override
  String get gameHintQueensRegionInRow =>
      'Cette couleur ne tient que dans cette ligne, donc le reste de la ligne ne peut pas avoir de couronne.';

  @override
  String get gameHintQueensRegionInCol =>
      'Cette couleur ne tient que dans cette colonne, donc le reste de la colonne ne peut pas avoir de couronne.';

  @override
  String get gameHintQueensRowInRegion =>
      'Cette ligne n’a de place que dans une couleur, donc le reste de cette couleur ne peut pas avoir de couronne.';

  @override
  String get gameHintQueensColInRegion =>
      'Cette colonne n’a de place que dans une couleur, donc le reste de cette couleur ne peut pas avoir de couronne.';

  @override
  String get gameHintStarsRegion =>
      'Cette couleur n’a plus de place que pour les étoiles qui lui manquent.';

  @override
  String get gameHintStarsRow =>
      'Cette ligne n’a plus de place que pour les étoiles qui lui manquent.';

  @override
  String get gameHintStarsCol =>
      'Cette colonne n’a plus de place que pour les étoiles qui lui manquent.';

  @override
  String get gameHintTangoEqual =>
      'Un signe = veut dire que les deux cases sont pareilles.';

  @override
  String get gameHintTangoCross =>
      'Un signe × veut dire que les deux cases sont l’inverse l’une de l’autre.';

  @override
  String get gameHintTangoPair =>
      'Deux cases côte à côte sont déjà pareilles, donc la suivante doit être l’autre.';

  @override
  String get gameHintTangoSandwich =>
      'Les cases de chaque côté sont pareilles, donc celle du milieu doit être l’autre.';

  @override
  String get gameHintTangoRowSuns => 'Cette ligne a déjà ses trois soleils.';

  @override
  String get gameHintTangoRowMoons => 'Cette ligne a déjà ses trois lunes.';

  @override
  String get gameHintTangoColSuns => 'Cette colonne a déjà ses trois soleils.';

  @override
  String get gameHintTangoColMoons => 'Cette colonne a déjà ses trois lunes.';

  @override
  String gameHintLatinBox(int digit) {
    return 'C’est la seule place pour un $digit dans ce bloc.';
  }

  @override
  String gameHintLatinRow(int digit) {
    return 'C’est la seule place pour un $digit dans cette ligne.';
  }

  @override
  String gameHintLatinCol(int digit) {
    return 'C’est la seule place pour un $digit dans cette colonne.';
  }

  @override
  String get gameHintLatinOnly =>
      'Un seul chiffre va ici. Les autres sont déjà dans sa ligne, sa colonne ou son bloc.';

  @override
  String get gameHintLatinOnlyLines =>
      'Un seul chiffre va ici. Les autres sont déjà dans sa ligne ou sa colonne.';

  @override
  String get gameHintLatinOnlySigns =>
      'Un seul chiffre va ici, une fois sa ligne, sa colonne et les signes pris en compte.';

  @override
  String get gameHintNonogramRowFill =>
      'Peu importe comment l’indice de cette ligne se place, il couvre cette case.';

  @override
  String get gameHintNonogramRowCross =>
      'Aucune façon de placer l’indice de cette ligne n’atteint cette case.';

  @override
  String get gameHintNonogramColFill =>
      'Peu importe comment l’indice de cette colonne se place, il couvre cette case.';

  @override
  String get gameHintNonogramColCross =>
      'Aucune façon de placer l’indice de cette colonne n’atteint cette case.';

  @override
  String get gameHintMinesStart =>
      'Commence ici. Cette case est toujours sûre.';

  @override
  String get gameHintMinesSafe =>
      'Ce nombre a déjà toutes ses mines sous drapeau, donc les autres cases autour sont sûres.';

  @override
  String get gameHintMinesFlag =>
      'Ce nombre exige que chaque case cachée autour de lui soit une mine.';

  @override
  String get gameHintMinesProofSafe =>
      'Les nombres autour de cette case prouvent qu’elle est sûre.';

  @override
  String get gameHintMinesProofMine =>
      'Les nombres autour de cette case prouvent que c’est une mine.';

  @override
  String get gameHintFlowPipe => 'Voici un tuyau entier, d’un point à l’autre.';

  @override
  String get gameHintPatchesOnly => 'Un seul patch rentre pour cet indice.';

  @override
  String get gameHintPatchesCell =>
      'Une case ici ne peut appartenir qu’à cet indice, ce qui ne lui laisse qu’un patch.';

  @override
  String get gameHintPatchesSqueeze =>
      'Les patchs autour ne laissent qu’une façon de placer celui-ci.';

  @override
  String get gameErrorGeneric => 'Impossible de joindre les jeux. Réessaie';

  @override
  String get gameInfoOpen => 'Comment jouer';

  @override
  String get gameInfoScoringTimed =>
      'Le plus rapide gagne. Le chrono s’arrête quand tu quittes. Même temps, même place.';

  @override
  String get gameInfoScoringGuesses =>
      'Le moins d’essais gagne. Le temps ne compte pas. Même nombre d’essais, même place.';

  @override
  String get gameInfoSameForEveryone =>
      'Aujourd’hui, tout le monde a le même puzzle.';

  @override
  String get savedMessagesTitle => 'Messages enregistrés';

  @override
  String homeScreenNoSearchResults(Object query) {
    return 'aucune discussion ne correspond à « $query »';
  }

  @override
  String get pullRevealSearchHint => 'Rechercher des discussions';

  @override
  String get pullRevealCollapseSemanticLabel =>
      'Masquer la recherche et les discussions archivées';

  @override
  String archivedChatsFolderLabel(Object count) {
    return 'discussions archivées ($count)';
  }

  @override
  String get archivedChatsFolderTitle => 'discussions archivées';

  @override
  String get pullRevealClearSearchSemanticLabel => 'Effacer la recherche';

  @override
  String get archivedChatsSheetTitle => 'Chats archivés';

  @override
  String archivedChatsSheetTitleCount(Object count) {
    return 'Chats archivés · $count';
  }

  @override
  String get archivedChatsSheetEmptyMessage => 'Plus rien d\'archivé';

  @override
  String get pinnedBadgeLabel => 'ÉPINGLÉ';

  @override
  String get chatRowActionMenuPinLabel => 'Épingler le chat';

  @override
  String get chatRowActionMenuUnpinLabel => 'Désépingler le chat';

  @override
  String get chatRowActionMenuArchiveLabel => 'Archiver le chat';

  @override
  String get chatRowActionMenuUnarchiveLabel => 'Désarchiver le chat';

  @override
  String get messageActionMenuSaveLabel => 'Enregistrer';

  @override
  String get messageActionMenuUnsaveLabel => 'Retirer';

  @override
  String get roomScreenSaveLimitSnack =>
      'Trop de messages enregistrés ici. Retires-en un d’abord';

  @override
  String get roomScreenSaveFailedSnack => 'Impossible d’enregistrer ça';

  @override
  String get threadOverlaySaveLimitToast =>
      'Trop de messages enregistrés ici. Retires-en un d’abord';

  @override
  String get threadOverlaySaveFailedToast => 'Impossible d’enregistrer ça';

  @override
  String get roomInfoScreenSharedContentSavedNote =>
      'toi seul vois les messages que tu enregistres ; un message épinglé, c’est l’inverse : toute la salle le voit.';

  @override
  String get roomInfoScreenOwnerBadgeNote =>
      'la petite médaille à côté d’un nom indique qui a créé cette salle.';

  @override
  String roomContentScreenSavedJumpSemantic(Object name) {
    return 'Aller au message enregistré de $name';
  }

  @override
  String roomContentScreenUnsaveSemantic(Object name) {
    return 'Retirer des enregistrés le message de $name';
  }

  @override
  String get muteSheetTitle => 'Mettre en sourdine';

  @override
  String get muteSheetSubtitle =>
      'Choisissez ce qui doit se taire, et pour combien de temps.';

  @override
  String get muteSheetNotificationsTitle => 'Notifications';

  @override
  String get muteSheetNotificationsSub => 'Aucune bannière, aucun son';

  @override
  String get muteSheetBadgesTitle => 'Compteur de non-lus';

  @override
  String get muteSheetBadgesSub =>
      'Aucun nombre sur la conversation, rien sur l\'icône de l\'app';

  @override
  String get muteSheetDurationLabel => 'Pendant combien de temps';

  @override
  String get muteDurationHour => '1 heure';

  @override
  String get muteDurationEightHours => '8 heures';

  @override
  String get muteDurationWeek => '1 semaine';

  @override
  String get muteDurationAlways => 'Toujours';

  @override
  String get muteSheetConfirmButton => 'Mettre en sourdine';

  @override
  String get muteSheetSaveButton => 'Enregistrer';

  @override
  String get muteSheetUnmuteButton => 'Réactiver';

  @override
  String get muteSummaryAll =>
      'Rien de cette conversation ne vous parvient : ni notification, ni compteur de non-lus.';

  @override
  String get muteSummaryNotificationsOnly =>
      'Aucune notification. Le compteur de non-lus continue de monter.';

  @override
  String get muteSummaryBadgesOnly =>
      'Aucun compteur de non-lus. Les notifications arrivent toujours.';

  @override
  String get muteSummaryNothingPicked =>
      'Choisissez au moins une chose à faire taire.';

  @override
  String muteUntilSentence(String when) {
    return 'Jusqu\'à $when.';
  }

  @override
  String get muteUntilAlwaysSentence => 'Jusqu\'à ce que vous la réactiviez.';

  @override
  String muteUntilDateAndTime(String date, String time) {
    return '$date, $time';
  }

  @override
  String get mutedBadgeLabel => 'EN SOURDINE';

  @override
  String get chatRowActionMenuMuteLabel => 'Mettre en sourdine';

  @override
  String get chatRowActionMenuUnmuteLabel => 'Réactiver la conversation';

  @override
  String get roomInfoScreenMuteLabel => 'SOURDINE';

  @override
  String get roomInfoScreenNotMutedRow => 'Pas en sourdine';

  @override
  String get attachmentMenuLocationLabel => 'Position';

  @override
  String get locationSheetSendCurrent => 'Envoyer la position actuelle';

  @override
  String get locationSheetSendCurrentDetail => 'Où vous êtes en ce moment';

  @override
  String get locationSheetLiveHeading => 'Partage en direct';

  @override
  String get locationSheetLiveDetail => 'S’arrête tout seul';

  @override
  String get locationShareFor15Minutes => 'Pendant 15 minutes';

  @override
  String get locationShareFor1Hour => 'Pendant 1 heure';

  @override
  String get locationShareFor8Hours => 'Pendant 8 heures';

  @override
  String get locationBubbleOpenInMaps => 'Ouvrir dans Plans';

  @override
  String get locationBubbleLiveBadge => 'EN DIRECT';

  @override
  String get locationBubbleEndedBadge => 'TERMINÉ';

  @override
  String locationBubbleLiveUntil(String time) {
    return 'En direct jusqu’à $time';
  }

  @override
  String locationBubbleLiveEnded(String time) {
    return 'Position en direct terminée à $time';
  }

  @override
  String get locationBubbleNoRecentUpdate => 'Aucune mise à jour récente';

  @override
  String locationBubbleAccuracy(int meters) {
    return '±$meters m';
  }

  @override
  String get locationBubbleStopSharing => 'Arrêter le partage';

  @override
  String get locationBubbleUnavailable => 'Position indisponible';

  @override
  String get locationBubbleNoMapsApp =>
      'Aucune application de cartes pour ouvrir ceci';

  @override
  String get locationBubbleCoordinatesCopied => 'Coordonnées copiées';

  @override
  String get locationCouldNotGetFix => 'Impossible d’obtenir votre position';

  @override
  String get locationCouldNotStartLiveShare =>
      'Impossible de démarrer le partage en direct';

  @override
  String get locationPermissionNeeded =>
      'L’accès à la position est nécessaire pour partager où vous êtes';

  @override
  String get locationPermissionBlockedTitle =>
      'L’accès à la position est désactivé';

  @override
  String get locationPermissionBlockedBody =>
      'MonkeyHub ne peut plus le demander ici. Activez l’accès à la position pour MonkeyHub dans Réglages.';

  @override
  String get locationServicesOffTitle =>
      'Les services de localisation sont désactivés';

  @override
  String get locationServicesOffBody =>
      'La localisation est désactivée sur cet appareil. Activez-la dans Réglages pour partager où vous êtes.';

  @override
  String get locationOpenSettings => 'Ouvrir les réglages';

  @override
  String get locationBackgroundSheetTitle => 'Si votre téléphone redémarre';

  @override
  String get locationBackgroundSheetBody =>
      'Votre partage en direct continue déjà quand vous quittez MonkeyHub. L’accès en arrière-plan couvre le reste : un redémarrage, une fermeture forcée, un téléphone tombé en panne de batterie qui revient.';

  @override
  String get locationBackgroundSheetKeepRunning => 'La reprendre toute seule';

  @override
  String get locationBackgroundSheetKeepRunningDetail =>
      'Votre téléphone vous demandera l’autorisation';

  @override
  String get locationBackgroundSheetAppOnly => 'La laisser arrêtée';

  @override
  String get locationBackgroundSheetAppOnlyDetail => 'Rien d’autre à autoriser';

  @override
  String get locationServiceNotificationTitle =>
      'Partage de votre position en direct';

  @override
  String get locationServiceNotificationBody =>
      'Touchez pour ouvrir la conversation, ou Arrêter pour y mettre fin';

  @override
  String get childPolicyScreenLocationLabel => 'Position';

  @override
  String get childPolicyScreenLocationOnDesc =>
      'Peut partager où il ou elle est, y compris en direct jusqu’à 8 heures';

  @override
  String get childPolicyScreenLocationOffDesc =>
      'Ne peut pas partager où il ou elle est';

  @override
  String get roomInfoScreenSavedMessagesLabel => 'MESSAGES ENREGISTRÉS';

  @override
  String get roomInfoScreenSavedMessagesCaption =>
      'toi seul peux les voir, et seulement depuis ce salon. ta discussion Messages enregistrés est distincte.';

  @override
  String get roomInfoScreenSavedMessagesEmpty =>
      'rien d’enregistré pour l’instant. maintiens un message et choisis ENREGISTRER.';

  @override
  String roomInfoScreenSavedMessageJumpSemantic(Object name) {
    return 'Aller au message enregistré de $name';
  }

  @override
  String roomInfoScreenSavedMessageUnsaveSemantic(Object name) {
    return 'Retirer des enregistrés le message de $name';
  }

  @override
  String get composerCaptureCameraModeLabel => 'appareil photo';

  @override
  String get composerCaptureVoiceModeLabel => 'message vocal';

  @override
  String get composerCaptureVideoNoteModeLabel => 'note vidéo';

  @override
  String composerCaptureModeButtonLabel(String mode) {
    return '$mode. Balayez à deux doigts ou utilisez les flèches pour changer de mode.';
  }

  @override
  String composerCaptureModeAnnouncement(String mode) {
    return '$mode sélectionné';
  }

  @override
  String get composerCaptureRecordingAnnouncement => 'Enregistrement démarré';

  @override
  String get composerCaptureLockedAnnouncement =>
      'Enregistrement verrouillé. Mains libres.';

  @override
  String get composerCaptureCancelledAnnouncement => 'Enregistrement supprimé';

  @override
  String get composerCaptureSentAnnouncement => 'Enregistrement envoyé';

  @override
  String composerCaptureRecordingLabel(String elapsed) {
    return 'Enregistrement, $elapsed';
  }

  @override
  String get composerCaptureHoldToRecordHint =>
      'Maintenez pour enregistrer, glissez pour changer';

  @override
  String get composerCaptureTapForCameraHint =>
      'Appuyez pour la caméra, glissez pour changer';

  @override
  String get composerCaptureSlideToCancelHint => 'glissez pour annuler';

  @override
  String get composerCaptureReleaseToCancelHint => 'relâchez pour annuler';

  @override
  String get composerCaptureTapToSendHint => 'appuyez pour envoyer';

  @override
  String get composerCaptureSendingLabel => 'envoi…';

  @override
  String composerCaptureTimeLeft(int seconds) {
    return '$seconds s restantes';
  }

  @override
  String get composerCaptureLockedCancel => 'Annuler';

  @override
  String get composerCaptureViewOnceLabel => 'Lecture unique';

  @override
  String get composerCaptureViewOnceVoiceHint =>
      'Ne pourra l\'écouter qu\'une fois';

  @override
  String get composerCaptureViewOnceVideoHint =>
      'Ne pourra la regarder qu\'une fois';

  @override
  String get composerCapturePauseLabel => 'Mettre en pause';

  @override
  String get composerCaptureResumeLabel => 'Reprendre l\'enregistrement';

  @override
  String get composerCaptureFlashLabel => 'Flash';

  @override
  String get composerCaptureReviewPlayLabel => 'Lire l\'enregistrement';

  @override
  String get composerCaptureReviewStopLabel => 'Arrêter la lecture';

  @override
  String get composerCaptureCancelLabel => 'supprimer l\'enregistrement';

  @override
  String get composerCaptureSendLabel => 'envoyer l\'enregistrement';

  @override
  String get composerCaptureLockLabel =>
      'glissez vers le haut pour verrouiller l\'enregistrement';

  @override
  String get composerCaptureMicPermissionTitle => 'Microphone requis';

  @override
  String get composerCaptureMicPermissionBody =>
      'MonkeyHub a besoin de votre microphone pour enregistrer un message vocal. Activez-le dans les Réglages et réessayez.';

  @override
  String get composerCaptureCameraPermissionTitle => 'Appareil photo requis';

  @override
  String get composerCaptureCameraPermissionBody =>
      'MonkeyHub a besoin de votre appareil photo et de votre microphone pour enregistrer une note vidéo. Activez-les dans les Réglages et réessayez.';

  @override
  String get composerCaptureRestrictedBody =>
      'L\'enregistrement est désactivé par une restriction sur cet appareil.';

  @override
  String get composerCaptureOpenSettingsLabel => 'Ouvrir les Réglages';

  @override
  String get composerCaptureUnavailableSnack =>
      'L\'enregistrement n\'est pas disponible sur cet appareil.';

  @override
  String get composerCaptureInterruptedSnack => 'Enregistrement interrompu.';

  @override
  String get composerCaptureStorageSnack =>
      'Impossible d\'enregistrer. Vérifiez votre espace libre.';

  @override
  String get videoNoteMessagePlayLabel => 'Lire la note vidéo';

  @override
  String get videoNoteMessagePauseLabel => 'Mettre la note vidéo en pause';

  @override
  String get videoNoteMessageLoadingLabel => 'Chargement de la note vidéo';

  @override
  String get videoNoteMessageUnavailableLabel => 'Note vidéo indisponible';

  @override
  String get videoNoteMessageRetryLabel => 'Réessayer la note vidéo';

  @override
  String get videoNoteMessageRetryHint => 'Appuyez pour réessayer';

  @override
  String get videoNoteMessageDiscardLabel => 'Supprimer la note vidéo';

  @override
  String get videoNoteScrubHint =>
      'Éloignez le doigt du cercle pour un défilement plus précis';

  @override
  String get videoNoteScrubHalf => 'Défilement à demi-vitesse';

  @override
  String get videoNoteScrubFine => 'Défilement précis';

  @override
  String videoNoteSpeedLabel(String speed) {
    return 'Vitesse de lecture $speed';
  }

  @override
  String get videoNoteAutoAdvanceOn => 'Lecture auto activée';

  @override
  String get videoNoteAutoAdvanceOff => 'Lecture auto désactivée';

  @override
  String get videoNoteAutoAdvanceSemanticLabel =>
      'Lire automatiquement la note vidéo suivante';

  @override
  String get composerCaptureStartRecordingLabel => 'Démarrer l\'enregistrement';

  @override
  String get attachmentMenuVideoNoteLabel => 'Note vidéo';

  @override
  String get cameraScreenPhotoModeLabel => 'Photo';

  @override
  String get cameraScreenVideoModeLabel => 'Vidéo';

  @override
  String get cameraScreenStartRecordingLabel => 'Démarrer l\'enregistrement';

  @override
  String get cameraScreenStopRecordingLabel => 'Arrêter l\'enregistrement';

  @override
  String get cameraScreenVideoFailedSnack =>
      'Impossible d\'enregistrer cette vidéo.';

  @override
  String get scheduleSheetTitle => 'Programmer le message';

  @override
  String get scheduleSheetSubtitle =>
      'Écrivez-le maintenant. Il partira quand vous voudrez.';

  @override
  String get scheduleSheetWhenLabel => 'Quand';

  @override
  String get schedulePresetInAnHour => 'Dans 1 heure';

  @override
  String get schedulePresetInEightHours => 'Dans 8 heures';

  @override
  String get schedulePresetTomorrowMorning => 'Demain matin';

  @override
  String get schedulePresetThisMorning => 'Ce matin';

  @override
  String get schedulePresetInAWeek => 'Dans 1 semaine';

  @override
  String get scheduleSheetCustomChip => 'Choisir une date';

  @override
  String get scheduleSheetConfirmButton => 'Programmer';

  @override
  String get scheduleSheetSaveButton => 'Enregistrer';

  @override
  String scheduleSendsAtSentence(String when) {
    return 'Envoi $when';
  }

  @override
  String scheduleWhenToday(String time) {
    return 'aujourd’hui à $time';
  }

  @override
  String scheduleWhenTomorrow(String time) {
    return 'demain à $time';
  }

  @override
  String scheduleWhenDated(String date, String time) {
    return 'le $date à $time';
  }

  @override
  String get scheduleTimePickerTitle => 'Choisir la date et l’heure';

  @override
  String get scheduleTimePickerBack => 'Choix rapides';

  @override
  String get scheduleTimePickerToday => 'Aujourd’hui';

  @override
  String get scheduleTimePickerTomorrow => 'Demain';

  @override
  String scheduledPillLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PROGRAMMÉS',
      one: '1 PROGRAMMÉ',
    );
    return '$_temp0';
  }

  @override
  String scheduledPillJoin(String label, String detail) {
    return '$label · $detail';
  }

  @override
  String scheduledPillSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages en attente d’envoi. Touchez pour les voir.',
      one: '1 message en attente d’envoi. Touchez pour le voir.',
    );
    return '$_temp0';
  }

  @override
  String get scheduledPillAttention => 'À VÉRIFIER';

  @override
  String get scheduledListTitle => 'Programmés';

  @override
  String get scheduledListSubtitle => 'Vous seul les voyez jusqu’à leur envoi.';

  @override
  String get scheduledListEmpty => 'Rien en attente d’envoi ici.';

  @override
  String get scheduledListSendNow => 'Envoyer maintenant';

  @override
  String get scheduledListChangeTime => 'Changer l’heure';

  @override
  String get scheduledListEdit => 'Modifier le texte';

  @override
  String get scheduledListDelete => 'Supprimer';

  @override
  String get scheduledListDeleteHeadline => 'Supprimer le message programmé';

  @override
  String get scheduledListDeleteBody => 'Il ne sera pas envoyé.';

  @override
  String get scheduledListSending => 'Envoi…';

  @override
  String get scheduledListFailedTitle => 'Envoi impossible';

  @override
  String get scheduledListRetry => 'Réessayer';

  @override
  String get scheduleErrorOutOfRange =>
      'Choisissez une heure comprise entre deux minutes et un an à partir de maintenant.';

  @override
  String get scheduleErrorTooMany =>
      'Trop de messages en attente ici. Envoyez-en ou supprimez-en d’abord.';

  @override
  String get scheduleErrorNotInEphemeral =>
      'Les messages de cette conversation s’effacent d’eux-mêmes : impossible de les programmer.';

  @override
  String get scheduleErrorNotMember =>
      'Vous ne faites plus partie de cette conversation.';

  @override
  String get scheduleErrorBlocked =>
      'Vous devez d’abord débloquer cette personne.';

  @override
  String get scheduleErrorGeneric => 'Ça n’a pas marché. Réessayez.';

  @override
  String get scheduleEditTitle => 'Modifier le message';

  @override
  String get composerScheduleAction => 'Programmer ce message';

  @override
  String composerScheduledBadgeSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages en attente d’envoi',
      one: '1 message en attente d’envoi',
    );
    return '$_temp0';
  }

  @override
  String get scheduledListShowAs => 'Afficher comme';

  @override
  String get scheduledIndicatorPill => 'Pastille';

  @override
  String get scheduledIndicatorBadge => 'Badge';

  @override
  String get scheduledIndicatorBoth => 'Les deux';

  @override
  String scheduleSheetQueuedRow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages déjà en attente',
      one: '1 message déjà en attente',
      zero: 'Rien en attente d’envoi',
    );
    return '$_temp0';
  }

  @override
  String get scheduledListShowAsRow => 'Comment ils apparaissent';

  @override
  String get scheduledIndicatorPillSub =>
      'Une barre au-dessus de la zone de texte. Touchez-la pour les voir.';

  @override
  String get scheduledIndicatorBadgeSub =>
      'Un compteur sur le bouton d’envoi. Rien ne s’affiche tant que vous n’écrivez pas.';

  @override
  String get scheduledIndicatorBothSub =>
      'La barre, plus le compteur pendant que vous écrivez.';

  @override
  String get scheduledBack => 'Retour';

  @override
  String get serverScreenTitle => 'serveur.';

  @override
  String get serverScreenSubtitle => 'Où vivent votre compte et vos messages';

  @override
  String get serverOnboardingTitle => 'choisissez un serveur.';

  @override
  String get serverOnboardingSubtitle =>
      'Cette version n\'en fournit aucun. Indiquez le vôtre';

  @override
  String get serverStatusConnected => 'Connecté';

  @override
  String get serverStatusDisconnected => 'Non connecté';

  @override
  String get serverBadgeDefault => 'Par défaut';

  @override
  String get serverBadgeSelfHosted => 'Auto-hébergé';

  @override
  String get serverNoneConfigured => 'Pas encore de serveur';

  @override
  String get serverActiveNowLabel => 'Utilisé';

  @override
  String get serverChoiceCloud => 'MonkeyHub';

  @override
  String get serverChoiceCloudSub => 'Le serveur fourni avec l\'application.';

  @override
  String get serverChoiceOwn => 'Votre propre serveur';

  @override
  String get serverChoiceOwnSub =>
      'Un backend Convex que vous gérez vous-même.';

  @override
  String get serverAddressHint => 'https://chat.example.com';

  @override
  String get serverAddressPaste => 'Coller';

  @override
  String get serverProblemMalformed => 'Ce n\'est pas une adresse web.';

  @override
  String get serverProblemBadScheme => 'Commencez par https:// ou http://.';

  @override
  String get serverProblemNoHost =>
      'Ajoutez l\'adresse de votre serveur après https://.';

  @override
  String get serverProblemCredentials =>
      'Retirez le nom d\'utilisateur et le mot de passe de l\'adresse.';

  @override
  String get serverInsecureTitle => 'Non chiffré';

  @override
  String get serverInsecureBody =>
      'Les téléphones bloquent le http non chiffré : cette adresse ne se connectera pas sur iOS ni Android. Utilisez https, ou passez par un tunnel.';

  @override
  String get serverTestCta => 'Tester la connexion';

  @override
  String get serverTestingLabel => 'Test en cours…';

  @override
  String get serverCheckReachable => 'Quelque chose a répondu';

  @override
  String get serverCheckConvex => 'C\'est un serveur Convex';

  @override
  String get serverCheckApp => 'MonkeyHub y est déployé';

  @override
  String get serverResultUnreachable => 'Rien n\'a répondu à cette adresse.';

  @override
  String get serverResultNotConvex =>
      'Quelque chose a répondu, mais ce n\'est pas un serveur Convex.';

  @override
  String get serverResultNotThisApp =>
      'C\'est un serveur Convex, mais MonkeyHub n\'y est pas déployé.';

  @override
  String get serverResultServerError =>
      'Le serveur a répondu, mais par une erreur.';

  @override
  String get serverResultReady => 'Prêt à se connecter.';

  @override
  String get serverConnectCta => 'Se connecter';

  @override
  String get serverConnectAnywayCta => 'Se connecter quand même';

  @override
  String get serverAlreadyConnectedCta => 'Déjà connecté';

  @override
  String get serverUseDefaultCta => 'Utiliser le serveur par défaut';

  @override
  String get serverChangeCta => 'Changer de serveur';

  @override
  String get serverAdvancedLabel => 'Avancé';

  @override
  String get serverSiteUrlExplain =>
      'La plupart des serveurs répondent à tout sur une seule adresse. Ne remplissez ceci que si le vôtre sert les actions HTTP ailleurs.';

  @override
  String get serverSiteUrlHint => 'Comme ci-dessus';

  @override
  String get serverSectionRecent => 'Récents';

  @override
  String get serverRecentForget => 'Oublier ce serveur';

  @override
  String get serverSwitchWarningTitle => 'Changer vous déconnecte';

  @override
  String get serverSwitchWarningBody =>
      'Les comptes et les conversations appartiennent à un seul serveur. Cet appareil se déconnecte, efface ce qu\'il a téléchargé et repart de zéro. Rien n\'est supprimé sur l\'un ou l\'autre serveur.';

  @override
  String get serverSwitchRolledBackTitle => 'Connexion impossible';

  @override
  String serverSwitchRolledBackBody(String host) {
    return '$host n\'a pas répondu, rien n\'a changé. Vous devrez vous reconnecter.';
  }

  @override
  String get serverSwitchStrandedBody =>
      'Aucun des deux serveurs n\'a pu se connecter. Vérifiez l\'adresse et réessayez.';

  @override
  String get serverSwitchRefusedBody =>
      'Cet appareil est configuré pour un enfant et ne peut pas changer de serveur.';

  @override
  String serverChipSemantics(String server) {
    return 'Changer de serveur. Actuellement $server.';
  }

  @override
  String get serverValueDefault => 'Par défaut';

  @override
  String get settingsScreenRowServer => 'SERVEUR';

  @override
  String get settingsScreenSectionAdvanced => 'AVANCÉ';

  @override
  String get serverSwitchingLabel => 'Changement de serveur…';

  @override
  String get serverRoleExplainAction => 'Qu\'est-ce que cela signifie ?';

  @override
  String get serverBadgeRibbonHomeserver => 'MAISON';

  @override
  String get serverBadgeRibbonSelfHosted => 'PERSO';

  @override
  String get serverBadgeHomeserver => 'Servi depuis le homeserver';

  @override
  String get serverBadgeHomeserverSemantics =>
      'Servi depuis le homeserver. Touchez pour en savoir plus.';

  @override
  String serverBadgeSelfHostedSemantics(String server) {
    return 'Serveur auto-hébergé : $server. Touchez pour en savoir plus.';
  }

  @override
  String get serverRoleHomeserverTitle => 'En cours sur le homeserver';

  @override
  String get serverRoleHomeserverBody =>
      'Les personnes qui gèrent MonkeyHub ont basculé le trafic vers leur serveur domestique pour un temps. Tout fonctionne pareil : c\'est volontaire, pas une panne.';

  @override
  String get serverRoleHomeserverWarnData =>
      'Ce que vous envoyez pendant cette période peut ne plus être là une fois le trafic revenu.';

  @override
  String get serverRoleHomeserverWarnSpeed =>
      'Une connexion domestique est plus lente que la normale : il peut y avoir de la latence.';

  @override
  String get serverRoleHomeserverWarnAuto =>
      'Vous n\'avez rien à faire. L\'application revient toute seule.';

  @override
  String get serverRoleSelfHostedTitle => 'Votre propre serveur';

  @override
  String get serverRoleSelfHostedBody =>
      'Cet appareil pointe vers un serveur que vous gérez. Modifiez-le dans Réglages › Avancé › Serveur.';

  @override
  String get serverValueHomeserver => 'Homeserver, pour le moment';

  @override
  String get serverChoiceCloudSubHomeserver =>
      'Servi depuis le homeserver pour un temps.';

  @override
  String get serverDirectiveChangedToast =>
      'Votre serveur a changé. Reconnexion…';

  @override
  String get loginScreenSignInWithPhone => 'sign in with your phone';

  @override
  String get loginScreenUsePasswordInstead => 'Utiliser un mot de passe';

  @override
  String get deviceLoginScreenHeroMuted => 'Scan to\n';

  @override
  String get deviceLoginScreenHeroInk => 'sign in';

  @override
  String get deviceLoginScreenIntro =>
      'Ouvre MonkeyHub sur ton téléphone, va dans Réglages puis Appareils, touche « Lier un nouvel appareil » et pointe l’appareil photo ici, ou saisis le code ci-dessous.';

  @override
  String get deviceLoginScreenWaiting => 'En attente d’approbation…';

  @override
  String get deviceLoginScreenApproved => 'Approuvé. Connexion en cours…';

  @override
  String get deviceLoginScreenDenied =>
      'Demande de connexion refusée sur ton téléphone';

  @override
  String get deviceLoginScreenGenericError =>
      'Un problème est survenu. Essaie un nouveau code';

  @override
  String get profileScreenScanToSignInLabel => 'Scanner pour se connecter';

  @override
  String get deviceLoginScanScreenHeroMuted => 'Scan to\n';

  @override
  String get deviceLoginScanScreenHeroInk => 'sign in';

  @override
  String get deviceLoginScanScreenIntro =>
      'Pointe l’appareil photo vers le code affiché sur ton ordinateur, ou saisis-le ci-dessous.';

  @override
  String get deviceLoginScanScreenScanButtonLabel => 'Scanner le code';

  @override
  String get deviceLoginScanScreenConfirmTitle =>
      'Se connecter sur cet appareil ?';

  @override
  String deviceLoginScanScreenConfirmBody(Object deviceInfo) {
    return '$deviceInfo veut se connecter à ton compte. N’approuve que si c’est toi, maintenant.';
  }

  @override
  String get deviceLoginScanScreenApproveButton => 'Approuver';

  @override
  String get deviceLoginScanScreenDenyButton => 'Refuser';

  @override
  String get deviceLoginScanScreenSuccess => 'Connecté sur ton autre appareil';

  @override
  String get deviceLoginScanScreenGenericError =>
      'Impossible d’approuver. Réessaie';

  @override
  String get authErrorDeviceLoginInvalid => 'Ce code n’est pas bon.';

  @override
  String get authErrorDeviceLoginExpired =>
      'Ce code a expiré. Obtiens-en un nouveau sur l’autre appareil.';

  @override
  String get deviceLoginScanScreenDeniedConfirmation =>
      'Demande de connexion refusée';

  @override
  String get roomAdminRoleAdmin => 'Admin';

  @override
  String get roomAdminActionViewProfile => 'Voir le profil';

  @override
  String get roomAdminActionPromote => 'Nommer admin';

  @override
  String get roomAdminActionPromoteSub =>
      'Pourra inviter, exclure et modifier le groupe';

  @override
  String get roomAdminActionDemote => 'Retirer le rôle d\'admin';

  @override
  String get roomAdminActionDemoteSub =>
      'Reste dans le groupe en tant que membre';

  @override
  String get roomAdminActionTransfer => 'Transférer la propriété';

  @override
  String get roomAdminActionTransferSub => 'Tu restes admin';

  @override
  String get roomAdminActionRemove => 'Exclure du groupe';

  @override
  String get roomAdminAddFriendsRow => 'Ajouter des amis';

  @override
  String get roomAdminInviteLinkRow => 'Lien d\'invitation';

  @override
  String get roomAdminJoinRequestsRow => 'Demandes d\'accès';

  @override
  String roomAdminTransferConfirmHeadline(Object name) {
    return 'Confier le groupe à $name ?';
  }

  @override
  String get roomAdminTransferConfirmBody =>
      'Cette personne devient propriétaire et peut supprimer le groupe. Tu restes admin, et elle seule peut te le rendre.';

  @override
  String get roomAdminTransferConfirmCta => 'Transférer';

  @override
  String roomAdminRemoveConfirmHeadline(Object name) {
    return 'Exclure $name ?';
  }

  @override
  String get roomAdminRemoveConfirmBody =>
      'Cette personne perd l\'accès au groupe et à tout son contenu. Elle peut être réinvitée, ou revenir par le lien d\'invitation.';

  @override
  String get roomAdminRemoveConfirmCta => 'Exclure';

  @override
  String get roomAdminGenericError => 'Ça n\'a pas marché. Réessaie.';

  @override
  String get roomAdminErrorNotMember => 'Tu n\'es plus dans ce groupe.';

  @override
  String get roomAdminErrorNotAdmin => 'Seuls les admins peuvent faire ça.';

  @override
  String get roomAdminErrorNotOwner =>
      'Seul le propriétaire du groupe peut faire ça.';

  @override
  String get roomAdminErrorNotGroup =>
      'Il n\'y a rien à administrer dans une conversation privée.';

  @override
  String get roomAdminErrorOwnerImmutable =>
      'Le rôle du propriétaire ne change qu\'en transférant le groupe.';

  @override
  String get roomAdminErrorInvitesLocked =>
      'Seuls les admins peuvent inviter dans ce groupe.';

  @override
  String get roomInviteSheetTitle => 'Lien d\'invitation';

  @override
  String get roomInviteSheetBlurb =>
      'Un lien et un code, et c\'est la même chose. Dès que tu en crées un nouveau, l\'ancien cesse de fonctionner.';

  @override
  String get roomInviteNoLinkYet =>
      'Ce groupe n\'a pas encore de lien d\'invitation.';

  @override
  String get roomInviteCreateButton => 'Créer un lien';

  @override
  String get roomInviteRegenerateButton => 'Nouveau lien';

  @override
  String get roomInviteRevokeButton => 'Révoquer le lien';

  @override
  String get roomInviteCopyLink => 'Copier le lien';

  @override
  String get roomInviteCopyCode => 'Copier le code';

  @override
  String get roomInviteShare => 'Partager';

  @override
  String get roomInviteLinkCopied => 'Lien copié.';

  @override
  String get roomInviteCodeCopied => 'Code copié.';

  @override
  String get roomInviteRegenerateHeadline => 'Créer un nouveau lien ?';

  @override
  String get roomInviteRegenerateBody =>
      'Le lien et le code actuels cessent de fonctionner immédiatement, partout où ils ont été partagés. Les membres actuels restent.';

  @override
  String get roomInviteRegenerateConfirm => 'Nouveau lien';

  @override
  String get roomInviteRevokeHeadline => 'Révoquer ce lien ?';

  @override
  String get roomInviteRevokeBody =>
      'Personne ne pourra plus entrer par lien tant que tu n\'en crées pas un autre. Les membres actuels restent.';

  @override
  String get roomInviteRevokeConfirm => 'Révoquer';

  @override
  String get roomInviteLimitsLabel => 'Limites';

  @override
  String get roomInviteExpiryLabel => 'Expire après';

  @override
  String get roomInviteMaxUsesLabel => 'Nombre d\'utilisations';

  @override
  String get roomInviteNeverExpires => 'Jamais';

  @override
  String get roomInviteUnlimited => 'Illimité';

  @override
  String roomInviteExpiryHours(Object count) {
    return '$count h';
  }

  @override
  String roomInviteExpiryDays(Object count) {
    return '$count j';
  }

  @override
  String get roomInviteLimitsApplyToNew =>
      'Ça s\'applique au lien que tu vas créer.';

  @override
  String get roomInviteLimitsApplyOnRegenerate =>
      'Ça s\'applique au prochain lien. Celui du dessus garde les limites avec lesquelles il a été créé.';

  @override
  String get roomInvitePermissionsLabel => 'Autorisations';

  @override
  String get roomInviteMembersCanInviteLabel =>
      'Les membres peuvent inviter leurs amis';

  @override
  String get roomInviteMembersCanInviteSub =>
      'Désactive-le et seuls les admins feront entrer du monde';

  @override
  String get roomInviteApprovalLabel => 'Approuver chaque arrivée';

  @override
  String get roomInviteApprovalSub =>
      'Ceux qui ont le lien demandent d\'abord, et un admin dit oui ou non';

  @override
  String roomInviteUsesCount(Object count) {
    return 'Utilisé $count fois';
  }

  @override
  String roomInviteUsesOfMax(Object max, Object used) {
    return '$used utilisations sur $max';
  }

  @override
  String roomInviteExpiresOn(Object date) {
    return 'Expire le $date';
  }

  @override
  String get roomInviteDeadExpired => 'Ce lien a expiré. Crées-en un nouveau.';

  @override
  String get roomInviteDeadExhausted =>
      'Ce lien n\'a plus d\'utilisations. Crées-en un nouveau.';

  @override
  String get roomInviteDeadRevoked => 'Ce lien a été révoqué.';

  @override
  String get roomInviteDeadGeneric => 'Ce lien ne fonctionne plus.';

  @override
  String get roomInviteFriendsTitle => 'Ajouter des amis';

  @override
  String get roomInviteFriendsBlurb =>
      'Ils recevront une invitation et pourront l\'accepter ou la refuser.';

  @override
  String get roomInviteFriendsSearchHint => 'Chercher des amis';

  @override
  String get roomInviteFriendsInviteButton => 'Inviter';

  @override
  String get roomInviteFriendsSent => 'Invité';

  @override
  String get roomInviteFriendsEmpty =>
      'Tous tes amis sont déjà là ou déjà invités.';

  @override
  String get roomInviteFriendsNoMatch => 'Aucun ami ne correspond.';

  @override
  String get roomInviteFriendsDone => 'OK';

  @override
  String get roomJoinRequestsTitle => 'Demandes d\'accès';

  @override
  String get roomJoinRequestsBlurb =>
      'Ces personnes ont utilisé le lien d\'invitation. Elles ne voient rien du groupe tant que tu n\'as pas dit oui.';

  @override
  String get roomJoinRequestsEmpty => 'Personne n\'attend.';

  @override
  String get roomJoinRequestsApprove => 'FAIRE ENTRER';

  @override
  String get roomJoinRequestsReject => 'NON';

  @override
  String roomInfoScreenInvitedLabel(Object count) {
    return 'INVITÉS · $count';
  }

  @override
  String get roomInfoScreenInviteAwaitingGuardian => 'En attente d\'un parent';

  @override
  String get roomInfoScreenInviteWithdraw => 'RETIRER';

  @override
  String roomInvitationCardFrom(Object inviter, Object members) {
    return 'De $inviter · $members membres';
  }

  @override
  String get roomInvitationCardJoin => 'Rejoindre';

  @override
  String get discoverScreenJoinByCodeTitle => 'Rejoindre avec un code';

  @override
  String get discoverScreenJoinByCodeSubtitle =>
      'Ouvre un groupe que quelqu\'un t\'a partagé';

  @override
  String get joinInviteTitle => 'Rejoindre un groupe';

  @override
  String get joinInviteBack => 'Retour';

  @override
  String get joinInviteCodeBlurb =>
      'Saisis le code qu\'on t\'a partagé. Un lien d\'invitation complet marche aussi.';

  @override
  String get joinInviteCodeLabel => 'Code d\'invitation';

  @override
  String get joinInviteCodeHint => 'Colle le lien ou tape le code';

  @override
  String get joinInviteCodeInvalid =>
      'Ça ne ressemble pas à un code d\'invitation.';

  @override
  String get joinInviteLookupButton => 'Continuer';

  @override
  String get joinInviteLookupFailed =>
      'Impossible de vérifier ce code. Vérifie ta connexion et réessaie.';

  @override
  String joinInviteMemberCount(Object count) {
    return '$count membres';
  }

  @override
  String get joinInviteJoinButton => 'Rejoindre le groupe';

  @override
  String get joinInviteRequestButton => 'Demander à entrer';

  @override
  String get joinInviteOpenNote =>
      'Tu verras les messages du groupe dès que tu l\'auras rejoint.';

  @override
  String get joinInviteApprovalNote =>
      'Un admin doit dire oui avant que tu puisses voir quoi que ce soit ici.';

  @override
  String get joinInviteOpenRoom => 'Ouvrir le groupe';

  @override
  String get joinInvitePendingHeadline => 'En attente d\'un admin';

  @override
  String get joinInvitePendingBody =>
      'Tu recevras une notification dès que quelqu\'un répondra.';

  @override
  String get joinInviteBadLinkHeadline => 'Cette invitation ne marche pas';

  @override
  String get joinInviteBadLinkBody =>
      'Vérifie le code, ou demande un nouveau lien.';

  @override
  String get joinInviteExpiredHeadline => 'Cette invitation a expiré';

  @override
  String get joinInviteExpiredBody =>
      'Demande un nouveau lien à la personne qui t\'a invité.';

  @override
  String get joinInviteExhaustedHeadline => 'Cette invitation est épuisée';

  @override
  String get joinInviteExhaustedBody =>
      'Elle était réglée pour un nombre limité d\'utilisations. Demandes-en une autre.';

  @override
  String get joinInviteRevokedHeadline => 'Cette invitation a été remplacée';

  @override
  String get joinInviteRevokedBody =>
      'Un admin a créé un nouveau lien. Demande-lui l\'actuel.';

  @override
  String get joinInviteWrongServerHeadline =>
      'Cette invitation vient d\'un autre serveur';

  @override
  String joinInviteWrongServerBody(Object host) {
    return 'Elle appartient à $host. Ton compte est sur un autre serveur, donc ce groupe n\'est pas accessible d\'ici.';
  }

  @override
  String get roomInviteErrorNotFound =>
      'Ce code d\'invitation ne correspond à rien.';

  @override
  String get roomInviteErrorRevoked =>
      'Cette invitation a été remplacée. Demande le lien actuel.';

  @override
  String get roomInviteErrorExpired => 'Cette invitation a expiré.';

  @override
  String get roomInviteErrorExhausted => 'Cette invitation est épuisée.';

  @override
  String get roomInviteErrorAlreadyMember =>
      'Cette personne est déjà dans le groupe.';

  @override
  String get roomInviteErrorAlreadyInvited =>
      'Cette personne a déjà été invitée.';

  @override
  String get roomInviteErrorSelf => 'Tu es déjà dans ce groupe.';

  @override
  String get roomInviteErrorInvitationGone =>
      'Cette invitation n\'existe plus.';

  @override
  String get roomInviteErrorRequestPending =>
      'Tu as déjà demandé à entrer. Un admin répondra.';

  @override
  String get roomInviteErrorRequestGone =>
      'Quelqu\'un a déjà répondu à cette demande.';

  @override
  String get roomInviteErrorRoomPrivate =>
      'On ne rejoint ce groupe que sur invitation.';

  @override
  String get roomInviteErrorInvalidLimits => 'Ces limites ne sont pas valides.';

  @override
  String approvalsScreenHeadlineRoomInviteOutgoing(
    Object child,
    Object other,
    Object room,
  ) {
    return '$child veut inviter $other dans $room';
  }

  @override
  String approvalsScreenHeadlineRoomInviteIncoming(
    Object child,
    Object other,
    Object room,
  ) {
    return '$other a invité $child dans $room';
  }

  @override
  String get approvalsScreenConsequenceRoomInviteOutgoing =>
      'L\'invitation part, et c\'est toujours l\'autre personne qui décide.';

  @override
  String approvalsScreenConsequenceRoomInviteIncoming(Object child) {
    return '$child verra l\'invitation et pourra l\'accepter ou la refuser. En approuvant, tu lui donnes aussi accès à ce groupe si elle accepte.';
  }

  @override
  String get roomAdminErrorCannotRemoveSelf =>
      'Tu ne peux pas t\'exclure toi-même. Quitte le groupe à la place.';

  @override
  String get roomAdminActionMessage => 'Envoyer un message';

  @override
  String get roomAdminActionVoiceCall => 'Appel audio';

  @override
  String get roomAdminActionVideoCall => 'Appel vidéo';

  @override
  String get roomAdminYouSuffix => 'Toi';

  @override
  String get roomInfoScreenSetPasswordButton => 'DÉFINIR';

  @override
  String get roomInfoScreenPasswordSetSnackbar => 'Mot de passe défini.';

  @override
  String get roomInfoScreenPasswordSetState => 'Mot de passe actif';

  @override
  String get roomInfoScreenPasswordUnsetState => 'Aucun mot de passe';

  @override
  String get roomInfoScreenPasswordCancel => 'Annuler';

  @override
  String get roomInfoScreenEditSave => 'Enregistrer';

  @override
  String get roomInfoScreenEditCancel => 'Annuler';

  @override
  String get roomInviteRotatedToast =>
      'Nouveau lien créé. L\'ancien ne fonctionne plus.';

  @override
  String get roomInviteRevokedToast => 'Lien d\'invitation révoqué.';

  @override
  String get newChatMenuTitle => 'Nouvelle discussion';

  @override
  String get newChatMenuCreateTitle => 'Créer un salon';

  @override
  String get newChatMenuCreateSub => 'Lance un groupe et invite du monde';

  @override
  String get newChatMenuJoinTitle => 'Rejoindre avec un code';

  @override
  String get newChatMenuJoinSub => 'Ouvre un groupe partagé avec toi';

  @override
  String get shareSheetTitle => 'Partager avec';

  @override
  String get shareSheetSuggestedHeading => 'Suggestions';

  @override
  String shareSheetPreviewItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pièces jointes',
      one: '1 pièce jointe',
    );
    return '$_temp0';
  }

  @override
  String shareSheetTooLargeDropped(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers dépassent la limite de $size et ont été ignorés',
      one: '1 fichier dépasse la limite de $size et a été ignoré',
    );
    return '$_temp0';
  }

  @override
  String shareSheetSendToSemantic(String title) {
    return 'Envoyer à $title';
  }

  @override
  String get settingsScreenRowSpeakerColors => 'COULEURS DES AUTEURS';

  @override
  String get settingsScreenValueSpeakerOff => 'Désactivé';

  @override
  String get settingsScreenValueSpeakerName => 'Noms';

  @override
  String get settingsScreenValueSpeakerBubble => 'Noms + bulles';

  @override
  String get speakerColorScreenTitle => 'couleurs des auteurs.';

  @override
  String get speakerColorScreenSubtitle => 'qui a dit ça, sans lire le nom';

  @override
  String get speakerColorScreenOffLabel => 'DÉSACTIVÉ';

  @override
  String get speakerColorScreenOffDescription =>
      'tout le monde dans le salon écrit avec la même encre.';

  @override
  String get speakerColorScreenNameLabel => 'NOMS';

  @override
  String get speakerColorScreenNameDescription =>
      'chacun garde sa propre couleur, sur son nom et autour de son visage.';

  @override
  String get speakerColorScreenBubbleLabel => 'BULLES';

  @override
  String get speakerColorScreenBubbleDescription =>
      'la couleur passe aussi dans ses messages : une série de cinq dit encore qui a écrit.';

  @override
  String get roomInfoScreenSpeakerColorsLabel => 'COULEURS';

  @override
  String get roomInfoScreenSpeakerColorsAutomatic => 'Automatique';

  @override
  String get roomInfoScreenSpeakerColorsCustom => 'Personnalisé';

  @override
  String get roomColorsScreenTitle => 'qui est qui.';

  @override
  String get roomColorsScreenSubtitle => 'la couleur de chaque personne';

  @override
  String get roomColorsScreenOffTitle =>
      'les couleurs des auteurs sont désactivées';

  @override
  String get roomColorsScreenOffBody =>
      'pour l\'instant tout le monde s\'affiche avec la même encre. activez-les et chacun ici aura la sienne.';

  @override
  String get roomColorsScreenOffAction => 'ACTIVER';

  @override
  String get roomColorsScreenOffHint =>
      's\'applique à tous les salons, pas seulement à celui-ci. aussi dans les réglages.';

  @override
  String get roomColorsScreenAutoChip => 'AUTO';

  @override
  String roomColorsScreenAlsoUsedBy(Object name) {
    return 'partagée avec $name';
  }

  @override
  String get roomColorsScreenResetAll => 'REVENIR À AUTOMATIQUE';

  @override
  String get roomColorsScreenLimitToast =>
      'C\'est le maximum qu\'un salon peut fixer.';

  @override
  String get roomColorsScreenFailedToast =>
      'Impossible d\'enregistrer cette couleur.';

  @override
  String roomColorsScreenSwatchSemantic(Object index) {
    return 'Couleur $index';
  }

  @override
  String get devicesScreenTitle => 'TES APPAREILS';

  @override
  String get devicesScreenSubtitle =>
      'Tous les endroits où tu t\'es connecté à ce compte.';

  @override
  String get devicesScreenLoading => 'vérification…';

  @override
  String get devicesScreenLoadFailed => 'impossible de charger tes appareils';

  @override
  String get devicesScreenThisDevice => 'CET APPAREIL';

  @override
  String get devicesScreenActiveNow => 'actif maintenant';

  @override
  String devicesScreenMinutesAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count minutes',
      one: 'il y a 1 minute',
    );
    return '$_temp0';
  }

  @override
  String devicesScreenHoursAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count heures',
      one: 'il y a 1 heure',
    );
    return '$_temp0';
  }

  @override
  String devicesScreenDaysAgo(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'il y a $count jours',
      one: 'il y a 1 jour',
    );
    return '$_temp0';
  }

  @override
  String get devicesScreenNoNotifications =>
      'les notifications n\'arrivent pas jusqu\'à celui-ci';

  @override
  String get devicesScreenRemove => 'RETIRER';

  @override
  String get devicesScreenRemoveTitle => 'RETIRER CET APPAREIL ?';

  @override
  String devicesScreenRemoveBody(Object name) {
    return '$name sera déconnecté et cessera de recevoir des notifications. Celui qui l\'a devra se reconnecter.';
  }

  @override
  String get devicesScreenRemoveConfirm => 'RETIRER';

  @override
  String get devicesScreenRemoveAll => 'Retirer tous les autres appareils';

  @override
  String get devicesScreenRemoveAllTitle =>
      'RETIRER TOUS LES AUTRES APPAREILS ?';

  @override
  String get devicesScreenRemoveAllBody =>
      'Ils seront tous déconnectés et cesseront de recevoir des notifications. Seul cet appareil reste connecté.';

  @override
  String get devicesScreenRemoveAllConfirm => 'TOUT RETIRER';

  @override
  String devicesScreenRemovedCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appareils retirés',
      one: '1 appareil retiré',
      zero: 'aucun autre appareil à retirer',
    );
    return '$_temp0';
  }

  @override
  String get devicesScreenRemoveFailed => 'impossible de retirer cet appareil';

  @override
  String get devicesScreenFootnote =>
      'Retirer un appareil le déconnecte et coupe ses notifications. L\'effet est immédiat : la prochaine chose que cet appareil tentera le renverra à l\'écran de connexion.';

  @override
  String get attachmentMenuPollLabel => 'Sondage';

  @override
  String get attachmentMenuChecklistLabel => 'Liste';

  @override
  String get attachmentMenuEventLabel => 'Événement';

  @override
  String get interactionKindPoll => 'Sondage';

  @override
  String get interactionKindQuiz => 'Quiz';

  @override
  String get interactionKindChecklist => 'Liste';

  @override
  String get interactionKindEvent => 'Événement';

  @override
  String get interactionBadgeAnonymous => 'Anonyme';

  @override
  String get interactionBadgeMultiple => 'Multiple';

  @override
  String get interactionBadgeClosed => 'Clos';

  @override
  String interactionPercent(int percent) {
    return '$percent %';
  }

  @override
  String interactionAndMore(int count, String names) {
    return '$names +$count';
  }

  @override
  String get interactionSeeWhoAnswered => 'Voir qui a répondu';

  @override
  String interactionRemoveItem(String label) {
    return 'Retirer $label';
  }

  @override
  String interactionChoiceSemantics(int count, String label) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voix',
      one: '1 voix',
    );
    return '$label, $_temp0';
  }

  @override
  String get interactionAddItemHint => 'Ajouter une ligne';

  @override
  String get interactionRetract => 'Retirer';

  @override
  String get interactionClose => 'Clore';

  @override
  String interactionVoteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voix',
      one: '1 voix',
    );
    return '$_temp0';
  }

  @override
  String interactionRsvpCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count réponses',
      one: '1 réponse',
    );
    return '$_temp0';
  }

  @override
  String interactionChecklistProgress(int done, int total) {
    return '$done sur $total faits';
  }

  @override
  String get interactionNoAnswers => 'Aucune réponse';

  @override
  String get interactionBeFirst => 'Sois le premier à répondre';

  @override
  String interactionFinalResults(String count) {
    return '$count · définitif';
  }

  @override
  String get interactionQuizRight => 'Correct';

  @override
  String get interactionQuizWrong => 'Presque';

  @override
  String interactionEventPast(String when) {
    return '$when · déjà passé';
  }

  @override
  String get interactionRespondentsTitlePoll => 'Qui a voté';

  @override
  String get interactionRespondentsTitleChecklist => 'Qui a coché';

  @override
  String get interactionRespondentsTitleEvent => 'Qui a répondu';

  @override
  String get interactionRespondentsFailed =>
      'Impossible de charger qui a répondu.';

  @override
  String get interactionRespondentsEmpty => 'Personne n\'a encore répondu.';

  @override
  String get interactionFilterAll => 'Tous';

  @override
  String get interactionRsvpGoing => 'Je viens';

  @override
  String get interactionRsvpMaybe => 'Peut-être';

  @override
  String get interactionRsvpNo => 'Je ne peux pas';

  @override
  String get interactionComposePollTitle => 'Nouveau sondage';

  @override
  String get interactionComposePollTagline => 'Demande au salon';

  @override
  String get interactionComposeChecklistTitle => 'Nouvelle liste';

  @override
  String get interactionComposeChecklistTagline => 'Une liste que tous cochent';

  @override
  String get interactionComposeEventTitle => 'Nouvel événement';

  @override
  String get interactionComposeEventTagline => 'Vois qui vient';

  @override
  String get interactionComposeQuestionLabel => 'Question';

  @override
  String get interactionComposeQuestionHint => 'Que veux-tu demander ?';

  @override
  String get interactionComposeTitleLabel => 'Titre';

  @override
  String get interactionComposeTitleHint => 'À quoi sert cette liste ?';

  @override
  String get interactionComposeEventNameLabel => 'Événement';

  @override
  String get interactionComposeEventNameHint => 'Il se passe quoi ?';

  @override
  String get interactionComposeOptionsLabel => 'Options';

  @override
  String get interactionComposeItemsLabel => 'Lignes';

  @override
  String interactionComposeOptionHint(int index) {
    return 'Option $index';
  }

  @override
  String interactionComposeItemHint(int index) {
    return 'Ligne $index';
  }

  @override
  String get interactionComposeAddOption => 'Ajouter une option';

  @override
  String get interactionComposeAddItem => 'Ajouter une ligne';

  @override
  String get interactionComposeRemoveRow => 'Retirer';

  @override
  String get interactionComposeMarkCorrect => 'Marquer comme bonne réponse';

  @override
  String get interactionComposeMultipleTitle => 'Réponses multiples';

  @override
  String get interactionComposeMultipleSub => 'En choisir plusieurs';

  @override
  String get interactionComposeAnonymousTitle => 'Anonyme';

  @override
  String get interactionComposeAnonymousOffSub =>
      'Tout le monde voit qui a voté';

  @override
  String get interactionComposeAnonymousOnSub => 'Personne ne voit qui a voté';

  @override
  String get interactionComposeQuizTitle => 'Mode quiz';

  @override
  String get interactionComposeQuizSub =>
      'Une seule bonne réponse, sans retour';

  @override
  String get interactionComposeExplanationLabel => 'Explication';

  @override
  String get interactionComposeExplanationHint =>
      'Affichée après la réponse (facultatif)';

  @override
  String get interactionComposeOthersMayCheckTitle =>
      'Tout le monde peut cocher';

  @override
  String get interactionComposeOthersMayCheckSub => 'Pas seulement toi';

  @override
  String get interactionComposeOthersMayAddTitle =>
      'Tout le monde peut ajouter';

  @override
  String get interactionComposeOthersMayAddSub =>
      'La liste peut grandir ensuite';

  @override
  String get interactionComposeWhenLabel => 'Quand';

  @override
  String get interactionComposePickStart => 'Choisis le début';

  @override
  String get interactionComposePickEnd => 'Ajouter une fin (facultatif)';

  @override
  String get interactionComposePlaceLabel => 'Lieu';

  @override
  String get interactionComposePlaceHint => 'Où ? (facultatif)';

  @override
  String get interactionComposeSendPoll => 'Envoyer le sondage';

  @override
  String get interactionComposeSendChecklist => 'Envoyer la liste';

  @override
  String get interactionComposeSendEvent => 'Envoyer l\'événement';

  @override
  String get interactionComposeErrorPrompt =>
      'Dis d\'abord ce que tu demandes.';

  @override
  String interactionComposeErrorOptions(int count) {
    return 'Un sondage a besoin d\'au moins $count options.';
  }

  @override
  String get interactionComposeErrorItems =>
      'Une liste a besoin d\'au moins une ligne.';

  @override
  String get interactionComposeErrorAnswer =>
      'Indique quelle option est la bonne.';

  @override
  String get interactionComposeErrorWhen => 'Choisis quand ça commence.';

  @override
  String get interactionComposeErrorEnd => 'La fin doit venir après le début.';

  @override
  String get interactionSendFailed => 'Ça n\'est pas parti.';

  @override
  String get interactionRefused => 'Ça n\'a pas été pris en compte.';

  @override
  String get messageReceiptsScreenTitle => 'Infos du message';

  @override
  String messageReceiptsSummary(Object read, Object total) {
    return '$read sur $total l’ont lu';
  }

  @override
  String get messageReceiptsEmptyState =>
      'Il n’y a encore personne d’autre dans ce salon';

  @override
  String get messageReceiptsSectionRead => 'Lu';

  @override
  String get messageReceiptsSectionDelivered => 'Remis';

  @override
  String get messageReceiptsSectionSent => 'Envoyé';

  @override
  String get messageReceiptsSectionHidden => 'Aucun accusé';

  @override
  String get messageReceiptsStateHidden => 'Non partagé';

  @override
  String get messageReceiptsStateWaiting => 'En attente';

  @override
  String messageReceiptsSemanticRead(Object day, Object name, Object time) {
    return '$name l’a lu $day à $time';
  }

  @override
  String messageReceiptsSemanticDelivered(
    Object day,
    Object name,
    Object time,
  ) {
    return '$name l’a reçu $day à $time';
  }

  @override
  String messageReceiptsSemanticSent(Object name) {
    return '$name ne l’a pas encore reçu';
  }

  @override
  String messageReceiptsSemanticHidden(Object name) {
    return '$name ne partage pas les accusés de lecture';
  }

  @override
  String get companionsScreenTitle => 'compagnons.';

  @override
  String get companionsScreenSubtitle =>
      'des aides qui vivent sur ce téléphone et n\'envoient rien nulle part';

  @override
  String get companionSebastianTagline => 'Traduit les messages';

  @override
  String get companionSebastianBlurb =>
      'Sebastian lit un message écrit dans une autre langue et te dit ce qu\'il raconte, ici, sur ton téléphone, sans que rien ne soit envoyé nulle part.';

  @override
  String get companionMarloweTagline => 'Aide générale';

  @override
  String get companionMarloweBlurb =>
      'Marlowe s\'occupe de tout ce qui n\'est pas de la traduction. Choisis un cerveau dès maintenant ; les compétences arriveront ensuite.';

  @override
  String get companionAssuranceOnDevice =>
      'Fonctionne entièrement sur cet appareil';

  @override
  String get companionAssurancePrivate =>
      'Tes messages ne quittent jamais ton téléphone';

  @override
  String get companionAssuranceOffline => 'Fonctionne sans connexion';

  @override
  String companionInstallAction(Object size) {
    return 'Installer · $size';
  }

  @override
  String get companionInstallOneTime =>
      'Téléchargement unique, conservé jusqu\'à ce que tu le supprimes';

  @override
  String companionInstallProgress(Object received, Object total) {
    return '$received sur $total';
  }

  @override
  String get companionInstallQueued =>
      'En attente de la fin d\'un autre téléchargement';

  @override
  String get companionInstallCancel => 'Annuler';

  @override
  String get companionInstallRetry => 'Réessayer';

  @override
  String companionInstallReady(Object name) {
    return '$name est prêt';
  }

  @override
  String get companionInstallFailedNetwork =>
      'Le téléchargement n\'a pas pu aboutir. Vérifie ta connexion et réessaie.';

  @override
  String get companionInstallFailedStorage =>
      'Il n\'y a pas assez d\'espace sur cet appareil. Libère de la place et réessaie.';

  @override
  String get companionInstallFailedUnknown =>
      'Le téléchargement n\'a pas pu aboutir.';

  @override
  String get companionUnsupportedPlatform =>
      'Les compagnons ne sont pas encore disponibles dans cette version de l\'app.';

  @override
  String companionBrainNeedsMemory(String size) {
    return 'Nécessite $size de mémoire';
  }

  @override
  String get sebastianTierSeniorDetail => 'Traductions plus fines';

  @override
  String get sebastianTierJuniorDetail => 'Fonctionne sur tout téléphone';

  @override
  String get sebastianLanguageUnlisted =>
      'Pas une de ses langues : résultats approximatifs';

  @override
  String get companionStatusNotInstalled => 'Non installé';

  @override
  String get companionStatusOff => 'Désactivé';

  @override
  String companionStatusTranslatingInto(Object language) {
    return 'Traduit vers $language';
  }

  @override
  String get companionStatusNoBrain => 'Rien de téléchargé pour le moment';

  @override
  String companionStatusBrainsReady(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count téléchargements prêts',
      one: '1 téléchargement prêt',
    );
    return '$_temp0';
  }

  @override
  String get companionStorageEmpty =>
      'Rien de téléchargé. Les compagnons n\'occupent aucun espace';

  @override
  String companionStorageUsed(Object size) {
    return 'Les compagnons occupent $size';
  }

  @override
  String get companionSectionGeneral => 'Général';

  @override
  String get companionSectionStorage => 'Stockage';

  @override
  String get companionBrainRemove => 'Supprimer';

  @override
  String companionBrainRemoveTitle(Object name) {
    return 'SUPPRIMER $name ?';
  }

  @override
  String companionRemoveTitle(Object name) {
    return 'SUPPRIMER $name ?';
  }

  @override
  String companionRemoveMessage(Object size) {
    return 'Cela libère $size. Tu peux le retélécharger à tout moment.';
  }

  @override
  String get companionRemoveConfirm => 'Supprimer';

  @override
  String get sebastianEnableLabel => 'Laisser Sebastian traduire';

  @override
  String get sebastianEnableDetail =>
      'Désactive pour l\'arrêter sans supprimer le téléchargement';

  @override
  String get sebastianLanguageSection => 'Traduire vers';

  @override
  String get sebastianLanguageFollowApp => 'Comme l\'app';

  @override
  String sebastianBrainDetail(Object size) {
    return 'Sur cet appareil · $size';
  }

  @override
  String sebastianCacheCount(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count traductions conservées',
      one: '1 traduction conservée',
    );
    return '$_temp0';
  }

  @override
  String get sebastianCacheClear => 'Effacer';

  @override
  String get marloweSkillsComingSoon =>
      'Marlowe ne sait encore rien faire : les compétences arrivent. Ce que tu peux faire dès maintenant, c\'est préparer un cerveau, pour que rien n\'attende un téléchargement le jour où elles arrivent.';

  @override
  String get marloweBrainsSection => 'Cerveau';

  @override
  String get marloweBrainsCaption =>
      'Plus il est grand, mieux il réfléchit et plus il met de temps à répondre. Tu peux en garder plusieurs et passer de l’un à l’autre.';

  @override
  String get marloweBrainTierSwift => 'Rapide';

  @override
  String get marloweBrainTierBalanced => 'Équilibré';

  @override
  String get marloweBrainTierDeep => 'Approfondi';

  @override
  String get translationSlabShowOriginal => 'Voir l\'original';

  @override
  String get translationSlabFailed => 'Ce message n\'a pas pu être traduit.';

  @override
  String get translationSlabRetry => 'Réessayer';

  @override
  String translationSlabByCompanion(Object name) {
    return 'Traduit par $name';
  }

  @override
  String translationSlabFromLanguage(Object language) {
    return 'Depuis $language';
  }

  @override
  String get messageActionMenuTranslateLabel => 'Traduire';

  @override
  String get messageActionMenuShowOriginalLabel => 'Voir l\'original';

  @override
  String get roomTranslateTitle => 'Traduire cette conversation';

  @override
  String get roomTranslateStopTitle => 'Arrêter la traduction';

  @override
  String get roomTranslateSectionLabel => 'TRADUCTION';

  @override
  String get roomTranslateOnRow => 'Conversation traduite';

  @override
  String get roomTranslateOffRow => 'Désactivé';

  @override
  String get roomTranslateNeedsSetUp => 'Configurer Sebastian';

  @override
  String roomTranslateWorking(Object done, Object total) {
    return 'Sebastian traduit · $done/$total';
  }

  @override
  String roomTranslateReading(Object language) {
    return 'Lecture en $language';
  }

  @override
  String get roomTranslateStop => 'ARRÊTER';

  @override
  String roomScreenAlreadyInLanguageSnack(Object language) {
    return 'Déjà en $language';
  }

  @override
  String get roomScreenTranslateRoomOffer =>
      'Traduire aussi le reste de la conversation ?';

  @override
  String get roomScreenTranslateRoomOfferAction => 'Tout traduire';

  @override
  String get settingsScreenCompanionsOff => 'Désactivé';

  @override
  String get settingsScreenCompanionsUnavailable => 'Indisponible';

  @override
  String companionBrainAlsoUsedBy(Object name) {
    return 'Également utilisé par $name';
  }

  @override
  String companionBrainSharedWarning(Object name) {
    return '$name utilise le même téléchargement et le perdra aussi.';
  }

  @override
  String get companionBrainInUse => 'Actif';

  @override
  String companionStatusUsingBrain(Object name) {
    return 'Utilise $name';
  }

  @override
  String companionInstallContinuesInBackground(Object name) {
    return 'Le téléchargement de $name continue. Réglages › Compagnons';
  }

  @override
  String settingsScreenCompanionsDownloading(Object percent) {
    return 'Téléchargement · $percent %';
  }

  @override
  String get companionInstallPause => 'Suspendre';

  @override
  String get companionInstallResume => 'Reprendre';

  @override
  String get companionInstallDiscard => 'Abandonner';

  @override
  String companionInstallPausedAt(Object received, Object total) {
    return 'Suspendu · $received sur $total';
  }

  @override
  String get companionInstallFailedIntegrity =>
      'Le fichier téléchargé ne correspond pas à ce que cette version attend. Reprise depuis le début.';

  @override
  String companionBannerDownloading(
    Object name,
    Object received,
    Object total,
  ) {
    return '$name · $received sur $total';
  }

  @override
  String companionBannerPaused(Object name, Object received, Object total) {
    return '$name suspendu · $received sur $total';
  }

  @override
  String translationSlabWakingUp(Object name) {
    return '$name se réveille…';
  }

  @override
  String get messageActionMenuTranslateAgainLabel => 'Retraduire';

  @override
  String get groupCallScreenShareLabel => 'Partager';

  @override
  String get groupCallScreenStopShareLabel => 'Arrêter';

  @override
  String get groupCallScreenShareStartingLabel => 'Démarrage…';

  @override
  String get groupCallScreenRingingLabel => 'Sonnerie…';

  @override
  String groupCallScreenSharingBy(String name) {
    return '$name partage son écran';
  }

  @override
  String get groupCallScreenYouAreSharing => 'Vous partagez votre écran';

  @override
  String get groupCallScreenDrawLabel => 'Dessiner';

  @override
  String get callScreenControlShare => 'Partager';

  @override
  String get callScreenControlStopShare => 'Arrêter';

  @override
  String get callScreenControlShareStarting => 'Démarrage…';

  @override
  String get screenShareStopDrawing => 'Arrêter de dessiner';

  @override
  String get screenShareDrawBoardIdle => 'Les dessins s\'affichent ici';

  @override
  String get screenShareOverlayHint =>
      'Affiche les dessins par-dessus les autres apps pendant le partage';

  @override
  String get screenShareOverlayAllow => 'Autoriser';

  @override
  String get callScreenControlDraw => 'Dessiner';

  @override
  String get callScreenControlMinimize => 'Réduire';

  @override
  String get inCallPillOngoingCall => 'Appel en cours';

  @override
  String get inCallPillReturn => 'Revenir';

  @override
  String get inCallPillSharing => 'Partage de votre écran';

  @override
  String get inCallPillDrawSemanticLabel => 'Dessiner sur l\'écran partagé';

  @override
  String get inCallPillStopSharingSemanticLabel => 'Arrêter le partage';

  @override
  String get screenShareUnsupported =>
      'Le partage d\'écran n\'est pas disponible sur cet appareil';

  @override
  String get screenShareEphemeralWarning =>
      'La protection contre les captures est désactivée pendant le partage';

  @override
  String get screenShareNotificationTitle => 'Partage de votre écran';

  @override
  String get screenShareNotificationBody =>
      'Tout le monde dans l\'appel peut le voir';

  @override
  String get screenShareNotificationStop => 'Arrêter';

  @override
  String screenShareSomeoneElsePresenting(String name) {
    return '$name partage déjà';
  }

  @override
  String get screenShareFailed => 'Impossible de démarrer le partage';

  @override
  String get screenSharePickerTitle => 'Partagez votre écran';

  @override
  String get screenSharePickerScreens => 'Écrans';

  @override
  String get screenSharePickerWindows => 'Fenêtres';

  @override
  String get screenSharePickerEmpty =>
      'Rien à partager pour l\'instant. Autorisez l\'enregistrement de l\'écran dans Réglages Système et réessayez';

  @override
  String get gameTellFriends => 'Prévenir tes amis';

  @override
  String get gameToldFriends => 'Amis prévenus';

  @override
  String get gameTellFriendsTitle => 'Prévenir tes amis ?';

  @override
  String get gameTellFriendsBody =>
      'ils reçoivent une notification avec ce résultat. envoi unique.';

  @override
  String get gameTellFriendsCancel => 'Pas maintenant';

  @override
  String get gameTellFriendsConfirm => 'Envoyer';

  @override
  String get gameTellFriendsSent => 'Envoyé, ils sont au courant';

  @override
  String get gameTellFriendsPrivate =>
      'Tes scores du jour sont privés, personne ne le verrait';

  @override
  String get gameTellFriendsFailed => 'Envoi impossible';

  @override
  String get settingsScreenFriendActivityLabel => 'ACTIVITÉ DES AMIS';

  @override
  String get settingsScreenFriendActivityOnBody =>
      'moments, points et résultats au fil de leurs publications';

  @override
  String get settingsScreenFriendActivityOffBody =>
      'rien. Leurs tableaux sont toujours là quand tu regardes';

  @override
  String get searchScreenActionWithGrownUp => 'Chez un grand';

  @override
  String get newChatMenuSearchHint => 'Cherche dans tes amis';

  @override
  String get newChatMenuNoFriendsYet =>
      'Pas encore d’amis. Trouve du monde dans Découvrir';

  @override
  String get newChatMenuNoFriendsMatch => 'Aucun ami ne correspond';

  @override
  String get newChatMenuOpenDmFailed => 'Impossible d’ouvrir ce chat. Réessaie';

  @override
  String get childPolicyScreenAddSomeoneLabel => 'Choisir parmi tes contacts';

  @override
  String get childPolicyScreenPickPersonHint => 'Cherche un nom ou un pseudo';

  @override
  String get childPolicyScreenPickPersonEmpty =>
      'Plus personne à ajouter parmi tes amis,\\ncherche quelqu’un d’autre';

  @override
  String get childPolicyScreenPickPersonNoMatch => 'Personne ne correspond';

  @override
  String get childPolicyScreenPickPersonFriendsHeader => 'Tes amis';

  @override
  String get childPolicyScreenPickPersonEveryoneHeader => 'Tous les autres';

  @override
  String get childPolicyScreenAddRoomLabel => 'Ajouter un salon';

  @override
  String get childPolicyScreenPickRoomHeading => 'Ajouter un salon';

  @override
  String childPolicyScreenPickRoomBlurb(String name) {
    return 'Un de tes propres salons. $name y entre tout de suite et peut y lire et écrire jusqu’à ce que tu le retires.';
  }

  @override
  String get childPolicyScreenPickRoomHint => 'Cherche dans tes salons';

  @override
  String get childPolicyScreenPickRoomEmpty =>
      'Plus aucun de tes salons à ajouter';

  @override
  String get childPolicyScreenPickRoomNoMatch => 'Aucun salon ne correspond';

  @override
  String childPolicyScreenRoomAdded(String name, String room) {
    return '$name est maintenant dans $room';
  }

  @override
  String get childPolicyScreenErrorAddRoomGeneric =>
      'Impossible d’ajouter ce salon. Réessaie';

  @override
  String get childPolicyScreenErrorRoomNotAllowed =>
      'Ce salon ne peut pas être ajouté ainsi';

  @override
  String get childPolicyScreenErrorRoomGone => 'Ce salon n’existe plus';

  @override
  String get newChatMenuFriendsHeader => 'Amis';

  @override
  String get roomChangeErrorGone =>
      'Cette suggestion a disparu. Un admin y a peut-être répondu.';

  @override
  String get roomChangeErrorNotYours =>
      'Seule la personne qui l\'a proposée peut la retirer.';

  @override
  String get roomChangeErrorNoChange => 'C\'est déjà ce qui est écrit.';

  @override
  String get roomChangeErrorMissingValue =>
      'Impossible d\'enregistrer ça tel quel.';

  @override
  String get roomChangeRequestsTitle => 'Suggestions';

  @override
  String get roomChangeRequestsBlurb =>
      'Ce sont des membres qui les proposent. Rien ne change tant que tu n\'as pas dit oui.';

  @override
  String get roomChangeRequestsEmpty => 'Aucune suggestion.';

  @override
  String get roomChangeRequestsApprove => 'PRENDRE';

  @override
  String get roomChangeRequestsReject => 'NON';

  @override
  String get roomChangeRequestsPhotoLabel => 'Nouvelle photo du groupe';

  @override
  String get roomChangeRequestsNameLabel => 'Nouveau nom';

  @override
  String get roomChangeRequestsDescriptionLabel => 'Nouvelle description';

  @override
  String get roomChangeRequestsUnknownLabel =>
      'Un changement que cette app ne sait pas encore afficher';

  @override
  String get roomChangeRequestsClearedValue => 'Rien, l\'enlever';

  @override
  String roomChangeRequestsSuggestedBy(Object name) {
    return '$name a proposé';
  }

  @override
  String get roomAdminChangeRequestsRow => 'Suggestions';

  @override
  String get roomInfoScreenSuggestNote => 'Un admin doit valider ça';

  @override
  String get roomInfoScreenSuggestAvatarNote =>
      'Un admin valide les nouvelles photos';

  @override
  String get roomInfoScreenSuggestRoomPictureSemantic =>
      'Proposer une photo de groupe';

  @override
  String get roomInfoScreenSuggestionSentToast => 'Envoyé aux admins';

  @override
  String get roomInfoScreenSuggestionAppliedToast =>
      'C\'est fait, tu peux modifier ce groupe';

  @override
  String get roomInfoScreenSuggestionWithdrawnToast => 'Retiré';

  @override
  String get roomInfoScreenSuggestionsLabel => 'TES SUGGESTIONS';

  @override
  String get roomInfoScreenSuggestionPhoto => 'Une nouvelle photo de groupe';

  @override
  String roomInfoScreenSuggestionName(Object value) {
    return 'Nom : $value';
  }

  @override
  String roomInfoScreenSuggestionDescription(Object value) {
    return 'Description : $value';
  }

  @override
  String get roomInfoScreenSuggestionOther => 'Un changement';

  @override
  String get roomInfoScreenSuggestionPending => 'En attente d\'un admin';

  @override
  String get roomInfoScreenSuggestionWithdraw => 'Retirer';

  @override
  String roomSuggestionBannerPhoto(Object name) {
    return '$name a proposé une nouvelle photo de groupe';
  }

  @override
  String roomSuggestionBannerName(Object name) {
    return '$name a proposé un nouveau nom';
  }

  @override
  String roomSuggestionBannerDescription(Object name) {
    return '$name a proposé une nouvelle description';
  }

  @override
  String roomSuggestionBannerMany(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count suggestions t\'attendent',
      one: '$count suggestion t\'attend',
    );
    return '$_temp0';
  }

  @override
  String get roomSuggestionBannerReview => 'Voir';

  @override
  String get roomSuggestionBannerSemantic =>
      'Suggestions de membres en attente de ton avis';

  @override
  String get gameInfoPlay => 'Jouer';

  @override
  String get gameInfoContinue => 'Continuer';

  @override
  String get gameInfoSeeResult => 'Voir ton résultat';

  @override
  String messageReceiptsDeliveredSummary(Object delivered, Object total) {
    return 'Remis à $delivered sur $total';
  }

  @override
  String get messageReceiptsSentLabel => 'Envoyé';

  @override
  String messageReceiptsSemanticDeliveredThenRead(
    Object deliveredDay,
    Object deliveredTime,
    Object name,
    Object readDay,
    Object readTime,
  ) {
    return '$name l’a reçu $deliveredDay à $deliveredTime et l’a lu $readDay à $readTime';
  }

  @override
  String get messageReceiptsStampRead => 'Lu';

  @override
  String get messageReceiptsStampDelivered => 'Remis';

  @override
  String get roomInviteCustom => 'Autre';

  @override
  String roomInviteCustomHours(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count heures',
      one: '$count heure',
    );
    return '$_temp0';
  }

  @override
  String roomInviteCustomDays(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '$count jour',
    );
    return '$_temp0';
  }

  @override
  String roomInviteCustomUses(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count utilisations',
      one: '$count utilisation',
    );
    return '$_temp0';
  }

  @override
  String get roomInviteUnitHours => 'Heures';

  @override
  String get roomInviteUnitDays => 'Jours';

  @override
  String get roomInviteStepperIncrease => 'Augmenter';

  @override
  String get roomInviteStepperDecrease => 'Diminuer';

  @override
  String get recordsLabel => 'Records';

  @override
  String get recordsBlurb => 'Le meilleur jamais réalisé : toi et tes amis';

  @override
  String recordsYourBest(Object value) {
    return 'Le tien $value';
  }

  @override
  String get recordsNoneYet => 'Personne encore';

  @override
  String get recordsEmpty =>
      'Résous un jeu et ton meilleur score arrivera ici.';

  @override
  String recordsSolves(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count réussites',
      one: '$count réussite',
    );
    return '$_temp0';
  }

  @override
  String recordsSetOn(Object date) {
    return 'Établi le $date';
  }

  @override
  String recordsReactSemantic(Object name) {
    return 'Réagir au record de $name';
  }

  @override
  String get recordsReactFailed => 'Impossible de réagir';

  @override
  String get recordsLoadFailed => 'Impossible de charger les records';

  @override
  String recordsHolderSemantic(Object game, Object name, Object value) {
    return '$game : record de $value par $name';
  }

  @override
  String get appearanceLabel => 'Apparence';

  @override
  String get appearanceMatchDevice => 'Comme l’appareil';

  @override
  String get appearanceMatchDeviceSub =>
      'Clair le jour, sombre la nuit, comme ton téléphone';

  @override
  String get appearanceOneTheme => 'Un seul thème';

  @override
  String get appearanceOneThemeSub => 'Le même look toute la journée';

  @override
  String get appearanceLightSlot => 'Mode clair';

  @override
  String get appearanceDarkSlot => 'Mode sombre';

  @override
  String get appearanceNow => 'Actuel';

  @override
  String appearanceAutoValue(Object name) {
    return 'Auto · $name';
  }

  @override
  String get themeScreenAssignHint =>
      'touche un thème pour l’utiliser en mode clair ou sombre · ⛶ pour l’aperçu complet';

  @override
  String get themeScreenCarouselUseLight => 'UTILISER EN MODE CLAIR';

  @override
  String get themeScreenCarouselUseDark => 'UTILISER EN MODE SOMBRE';

  @override
  String get themeScreenCarouselIsLight => 'TON THÈME CLAIR';

  @override
  String get themeScreenCarouselIsDark => 'TON THÈME SOMBRE';

  @override
  String get onboardingThemeTitle => 'à ton image.';

  @override
  String get onboardingThemeBody =>
      'choisis un style. tu pourras le changer à tout moment dans les réglages.';

  @override
  String get onboardingThemeYourTheme => 'TON THÈME';

  @override
  String get onboardingThemeContinue => 'CONTINUER';

  @override
  String get dropHintNoTarget => 'Déposez sur une conversation pour envoyer';

  @override
  String get dropNothingToSend => 'Rien ici ne peut être envoyé';

  @override
  String dropSendPhotos(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer $count photos',
      one: 'Envoyer la photo',
    );
    return '$_temp0';
  }

  @override
  String dropSendVideos(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer $count vidéos',
      one: 'Envoyer la vidéo',
    );
    return '$_temp0';
  }

  @override
  String dropSendAudio(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer $count fichiers audio',
      one: 'Envoyer l’audio',
    );
    return '$_temp0';
  }

  @override
  String dropSendFiles(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer $count fichiers',
      one: 'Envoyer le fichier',
    );
    return '$_temp0';
  }

  @override
  String dropSendItems(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Envoyer $count éléments',
      one: 'Envoyer l’élément',
    );
    return '$_temp0';
  }

  @override
  String get dropSendText => 'Ajouter au message';

  @override
  String get dropSendLink => 'Ajouter le lien';

  @override
  String dropTargetTo(String name) {
    return 'Vers $name';
  }

  @override
  String dropNoticeTooLarge(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers dépassent $size',
      one: '1 fichier dépasse $size',
    );
    return '$_temp0';
  }

  @override
  String get dropNoticeFolder => 'Les dossiers ne peuvent pas être envoyés';

  @override
  String dropNoticeEmpty(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers vides sont ignorés',
      one: 'Un fichier vide est ignoré',
    );
    return '$_temp0';
  }

  @override
  String get dropNoticeNotAllowed =>
      'Les pièces jointes ne sont pas autorisées ici';

  @override
  String dropNoticeAsFile(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count seront envoyés comme fichiers',
      one: 'Sera envoyé comme fichier',
    );
    return '$_temp0';
  }

  @override
  String dropNoticeFragile(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ne s’afficheront pas partout',
      one: 'Ne s’affichera pas partout',
    );
    return '$_temp0';
  }

  @override
  String get dropKindPhoto => 'photo';

  @override
  String get dropKindVideo => 'vidéo';

  @override
  String get dropKindAudio => 'audio';

  @override
  String get dropKindFile => 'fichier';

  @override
  String get dropKindFolder => 'dossier';

  @override
  String get dropKindText => 'texte';

  @override
  String get dropKindLink => 'lien';

  @override
  String dropMoreCount(Object count) {
    return '+$count';
  }

  @override
  String dropNoticeBatchFull(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fichiers n’entrent pas dans cet envoi',
      one: '1 fichier n’entre pas dans cet envoi',
    );
    return '$_temp0';
  }

  @override
  String get expressionActionFailed => 'Impossible de faire ça. Réessaie.';

  @override
  String get expressionBackspace => 'Effacer';

  @override
  String get expressionCreateSticker => 'Créer un sticker';

  @override
  String get expressionDeleteSticker => 'Supprimer de mes stickers';

  @override
  String get expressionFavorite => 'Ajouter aux favoris';

  @override
  String get expressionFavorited => 'Ajouté aux favoris';

  @override
  String get expressionFavorites => 'Favoris';

  @override
  String expressionGifSemantics(String title) {
    return 'GIF : $title';
  }

  @override
  String get expressionLoadFailed =>
      'Chargement impossible. Vérifie ta connexion.';

  @override
  String get expressionMediaNotAllowed =>
      'Tes réglages familiaux ne permettent pas d’envoyer des images.';

  @override
  String get expressionMyStickers => 'Mes stickers';

  @override
  String get expressionNoFavorites =>
      'Appuie longuement sur un GIF ou un sticker pour l’ajouter aux favoris.';

  @override
  String get expressionNoRecents =>
      'Les GIF et stickers que tu envoies apparaîtront ici.';

  @override
  String get expressionNoResults => 'Aucun résultat';

  @override
  String get expressionNoStickers => 'Pas encore de stickers ici.';

  @override
  String get expressionOpenPanel => 'Emoji, GIF et stickers';

  @override
  String get expressionOptionsHint => 'Afficher les options';

  @override
  String expressionPackCredit(String author, String license) {
    return 'Illustrations : $author · $license';
  }

  @override
  String get expressionPlayGifHint => 'lire';

  @override
  String get expressionRecent => 'Récents';

  @override
  String get expressionReport => 'Signaler';

  @override
  String get expressionReported => 'Merci, c’est signalé.';

  @override
  String get expressionRetry => 'Réessayer';

  @override
  String get expressionSearchKlipy => 'Rechercher sur KLIPY';

  @override
  String get expressionShowKeyboard => 'Afficher le clavier';

  @override
  String get expressionSuggestionsLabel => 'Suggestions de stickers';

  @override
  String get expressionTabEmoji => 'Emoji';

  @override
  String get expressionTabGifs => 'GIF';

  @override
  String get expressionTabStickers => 'Stickers';

  @override
  String get expressionTrending => 'Tendances';

  @override
  String get expressionUnfavorite => 'Retirer des favoris';

  @override
  String get expressionUnfavorited => 'Retiré des favoris';

  @override
  String replyIndicatorStickerLabel(String emoji) {
    return 'Sticker $emoji';
  }

  @override
  String get settingsAutoplayExpressionsLabel =>
      'Lecture auto des GIF et stickers';

  @override
  String get settingsAutoplayExpressionsOffBody =>
      'Ils restent immobiles jusqu’à ce que tu en touches un. Économise des données.';

  @override
  String get settingsForkFullScreenLabel =>
      'Choix en plein écran au glissement';

  @override
  String get settingsForkFullScreenOnBody =>
      'Quand tu glisses vers le haut dans une discussion, l’écran se coupe en deux : une moitié pour l’éphémère, l’autre pour la discussion vocale.';

  @override
  String get settingsForkFullScreenOffBody =>
      'Quand tu glisses vers le haut dans une discussion, deux boutons suivent ton doigt.';

  @override
  String get settingsAutoplayExpressionsOnBody =>
      'Les GIF et stickers animés se lancent tout seuls. Réduire les animations les met en pause.';

  @override
  String get settingsAlbumCardsLabel => 'Albums photo en cartes';

  @override
  String get settingsAlbumCardsOffBody =>
      'Plusieurs photos dans un message s’affichent en grille.';

  @override
  String get settingsAlbumCardsOnBody =>
      'Plusieurs photos dans un message arrivent en pile, à faire défiler d’un geste.';

  @override
  String get settingsStickerSuggestionsBody =>
      'Taper un seul emoji affiche des stickers assortis au-dessus du champ de message.';

  @override
  String get settingsStickerSuggestionsLabel => 'Suggestions de stickers';

  @override
  String get stickerMakerEmojiLabel => 'C’est quel emoji ?';

  @override
  String get stickerMakerFailed =>
      'Impossible d’enregistrer le sticker. Réessaie.';

  @override
  String get stickerMakerMoreEmoji => 'Plus d’emoji';

  @override
  String get stickerMakerPreview => 'Aperçu du sticker';

  @override
  String get stickerMakerRemoveBackground => 'Supprimer l’arrière-plan';

  @override
  String get stickerMakerSave => 'Enregistrer';

  @override
  String get stickerMakerSaved => 'Sticker ajouté à Mes stickers';

  @override
  String get stickerMakerShape => 'Forme';

  @override
  String get stickerMakerShapeCircle => 'Cercle';

  @override
  String get stickerMakerShapeOriginal => 'Originale';

  @override
  String get stickerMakerShapeRounded => 'Carré arrondi';

  @override
  String get stickerMakerTitle => 'Nouveau sticker';

  @override
  String get stickerMakerTooMany =>
      'Tu as atteint la limite de stickers. Supprimes-en un pour faire de la place.';

  @override
  String get expressionExpandPanel => 'Agrandir le panneau';

  @override
  String get expressionCollapsePanel => 'Réduire le panneau';

  @override
  String get expressionPackStore => 'Packs de stickers';

  @override
  String get expressionPackSearchHint => 'Rechercher des packs';

  @override
  String get expressionPacksAdded => 'Ajoutés';

  @override
  String get expressionPacksMore => 'Plus de packs';

  @override
  String get expressionPackAdd => 'Ajouter';

  @override
  String get expressionPackRemove => 'Retirer';

  @override
  String expressionPackStickerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
    );
    return '$_temp0';
  }

  @override
  String get expressionNoPacksFound => 'Aucun pack trouvé';

  @override
  String get expressionAllPacksAdded => 'Tu as ajouté tous les packs.';

  @override
  String expressionPackReorder(String title) {
    return 'Réorganiser $title';
  }

  @override
  String expressionAddPackFromSticker(String title) {
    return 'Ajouter le pack « $title »';
  }

  @override
  String expressionPackAddedToast(String title) {
    return '« $title » ajouté à tes stickers';
  }

  @override
  String get expressionPacksFromKlipy => 'Plus de stickers sur KLIPY';

  @override
  String expressionSearchKlipyFor(String query) {
    return 'Chercher « $query » sur KLIPY';
  }

  @override
  String get expressionHideKeyboard => 'Masquer le clavier';

  @override
  String get expressionSearchStickers => 'Rechercher des stickers';

  @override
  String get expressionYourStickers => 'Vos stickers';

  @override
  String get chatListYesterday => 'Hier';

  @override
  String get roomLayoutScreenCardsLayoutLabel => 'CARTES';

  @override
  String get roomLayoutScreenCardsLayoutDescription =>
      'chaque salon dans sa propre carte, chaque détail affiché.';

  @override
  String get homeScreenTitle => 'Discussions';

  @override
  String get glassScreenNativeLabel => 'Liquid Glass d’iOS';

  @override
  String get glassScreenNativeOnBody =>
      'iOS dessine lui-même la barre d’onglets. Les curseurs ci-dessous règlent le reste de l’app.';

  @override
  String get glassScreenNativeOffBody =>
      'MonkeyHub dessine son propre verre partout, réglé par les curseurs ci-dessous.';

  @override
  String get glassScreenHeading => 'Verre';

  @override
  String get glassStyleHeader => 'Style';

  @override
  String get glassStyleLiquidTitle => 'Liquid Glass';

  @override
  String get glassStyleLiquidBody =>
      'Le verre d’Apple, dessiné par iOS. Les boutons de l’app s’y accordent.';

  @override
  String get glassStyleFrostedTitle => 'Givré';

  @override
  String get glassStyleFrostedBody =>
      'Le verre de MonkeyHub. Réglez chaque curseur vous-même.';

  @override
  String get glassStyleRecommended => 'Recommandé';

  @override
  String get glassStyleLiquidFooter =>
      'Rien à régler : iOS gère le flou, la teinte et la lumière. Choisissez Givré pour façonner le verre vous-même.';

  @override
  String get acctSectionPrivacy => 'Confidentialité';

  @override
  String get acctSectionAccount => 'Compte';

  @override
  String get acctSectionFamily => 'Famille';

  @override
  String get acctSectionThisPhone => 'Ce téléphone';

  @override
  String get acctRowVisibility => 'Visibilité du profil';

  @override
  String get acctRowBlocked => 'Utilisateurs bloqués';

  @override
  String get acctRowApprovals => 'Approbations';

  @override
  String get acctNothingWaiting => 'Rien en attente';

  @override
  String get acctRowLinked => 'Comptes associés';

  @override
  String get acctRowScanToSignIn => 'Scanner pour se connecter';

  @override
  String get acctRowSetUpRecovery => 'Configurer la phrase de récupération';

  @override
  String get acctRowChangeRecovery => 'Changer la phrase de récupération';

  @override
  String get acctSignOut => 'Se déconnecter';

  @override
  String get acctDeleteAccount => 'Supprimer le compte';

  @override
  String get acctConfirmDelete => 'Touchez à nouveau pour supprimer';

  @override
  String get acctHandPhoneBack => 'Rendre ce téléphone';

  @override
  String get acctMyGrownUps => 'Mes adultes';

  @override
  String get acctActionMessage => 'Message';

  @override
  String get acctActionAddFriend => 'Ajouter';

  @override
  String get acctActionRequested => 'Demandé';

  @override
  String get acctActionAccept => 'Accepter';

  @override
  String get acctActionNotAccepting => 'Fermé';

  @override
  String get acctActionUnfriend => 'Retirer';

  @override
  String get acctActionBlock => 'Bloquer';

  @override
  String get acctActionReport => 'Signaler';

  @override
  String get acctStatusFriends => 'Vous êtes amis';

  @override
  String get acctStatusRequestSent => 'Demande envoyée';

  @override
  String get acctStatusWantsToConnect => 'Veut être ami avec vous';

  @override
  String get acctStatusNotConnected => 'Pas en contact';

  @override
  String get acctPresenceOnline => 'En ligne';

  @override
  String get acctPresenceAway => 'Absent';

  @override
  String get acctPresenceOffline => 'Hors ligne';

  @override
  String get acctProfilePhoto => 'Photo de profil';

  @override
  String get acctSaveToPhotos => 'Enregistrer dans Photos';

  @override
  String get acctTakeSelfie => 'Prendre un selfie';

  @override
  String get acctChooseFromLibrary => 'Choisir dans la photothèque';

  @override
  String get acctViewPhoto => 'Voir la photo';

  @override
  String get acctPhotoUpdateFailed =>
      'Impossible de mettre à jour ta photo. Réessaie.';

  @override
  String get acctCancel => 'Annuler';

  @override
  String get acctSave => 'Enregistrer';

  @override
  String get acctChange => 'Modifier';

  @override
  String get acctNotNow => 'Pas maintenant';

  @override
  String get acctAddEmail => 'Ajouter un e-mail';

  @override
  String get acctEditNameTitle => 'Modifier le nom';

  @override
  String get acctAddNameTitle => 'Ajoutez votre nom';

  @override
  String get acctEditEmailTitle => 'Modifier l’e-mail';

  @override
  String get acctChangeUsernameTitle => 'Changer de nom d’utilisateur ?';

  @override
  String get onboardingLookTitle => 'À votre image';

  @override
  String get onboardingLookBody =>
      'Choisissez un style. Vous pourrez le changer à tout moment dans Réglages.';

  @override
  String get onboardingEssentials => 'Essentiels';

  @override
  String get onboardingEssentialsSub => 'Sobres et natifs';

  @override
  String get onboardingCharacters => 'Avec caractère';

  @override
  String get onboardingCharactersSub => 'La même app, plus de personnalité';

  @override
  String get onboardingLightMode => 'Mode clair';

  @override
  String get onboardingDarkMode => 'Mode sombre';

  @override
  String get onboardingNow => 'Actuel';

  @override
  String get onboardingContinue => 'Continuer';

  @override
  String get onboardingIconTitle => 'Votre icône d’app';

  @override
  String get onboardingIconBody =>
      'Gardez votre icône, laissez-la suivre votre thème ou choisissez-en une autre.';

  @override
  String get onboardingIconIosNote =>
      'iOS affiche une courte alerte à chaque changement d’icône.';

  @override
  String get appIconAndroidNote =>
      'L’icône de l’écran d’accueil change la prochaine fois que vous quittez l’app.';

  @override
  String get onboardingGetStarted => 'C’est parti';

  @override
  String get appIconMatchTheme => 'Selon le thème';

  @override
  String get appIconCurrent => 'Actuelle';

  @override
  String get appIconSectionCollection => 'Collection MonkeyHub';

  @override
  String get appIconSectionThemes => 'Icônes des thèmes';

  @override
  String get appIconScreenTitle => 'Icône de l’app';

  @override
  String get appIconMatchFooter =>
      'Selon le thème change l’icône avec votre thème sombre, pour qu’elle ne bascule pas au fil de la journée.';

  @override
  String get loginTitleReturning => 'Bon retour';

  @override
  String get loginTitleFirst => 'Bienvenue sur MonkeyHub';

  @override
  String get loginTitleSignUp => 'Créez votre compte';

  @override
  String get loginTitleReset => 'Réinitialisez votre mot de passe';

  @override
  String get loginSubtitleSignIn =>
      'Connectez-vous pour reprendre là où vous en étiez.';

  @override
  String get loginSubtitleFirst =>
      'Connectez-vous, ou créez un compte en quelques secondes.';

  @override
  String get loginSubtitleSignUp =>
      'Un nom d’utilisateur et un mot de passe suffisent.';

  @override
  String get loginSubtitleReset =>
      'Saisissez votre phrase de récupération de 12 mots et choisissez un nouveau mot de passe.';

  @override
  String get loginCtaSignIn => 'Se connecter';

  @override
  String get loginCtaSignUp => 'Créer un compte';

  @override
  String get loginCtaReset => 'Réinitialiser';

  @override
  String get loginNoAccountPrompt => 'Nouveau ? ';

  @override
  String get loginCreateAccountLink => 'Créer un compte';

  @override
  String get loginHaveAccountPrompt => 'Déjà un compte ? ';

  @override
  String get loginSignInLink => 'Se connecter';

  @override
  String get loginForgotPassword => 'Mot de passe oublié ?';

  @override
  String get loginChildAccount => 'Configurer un compte enfant';

  @override
  String get loginBackToSignIn => 'Retour à la connexion';

  @override
  String get loginWithPhone => 'Se connecter avec votre téléphone';

  @override
  String get loginUsernameField => 'Nom d’utilisateur';

  @override
  String get loginPasswordField => 'Mot de passe';

  @override
  String get loginConfirmPasswordField => 'Confirmer le mot de passe';

  @override
  String get loginNameField => 'Nom (facultatif)';

  @override
  String get loginRecoveryPhraseField =>
      'Votre phrase de récupération de 12 mots';

  @override
  String get loginNewPasswordField => 'Nouveau mot de passe';

  @override
  String get roomHeaderStatusOnline => 'En ligne';

  @override
  String roomHeaderStatusMembers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count membres',
      one: '$count membre',
    );
    return '$_temp0';
  }

  @override
  String get roomHeaderLastSeenJustNow => 'Vu à l’instant';

  @override
  String roomHeaderLastSeenMinutes(int minutes) {
    return 'Vu il y a $minutes min';
  }

  @override
  String roomHeaderLastSeenToday(String time) {
    return 'Vu aujourd’hui à $time';
  }

  @override
  String roomHeaderLastSeenYesterday(String time) {
    return 'Vu hier à $time';
  }

  @override
  String roomHeaderLastSeenDate(String date, String time) {
    return 'Vu le $date à $time';
  }

  @override
  String get roomHeaderSeenShortJustNow => 'Vu à l’instant';

  @override
  String roomHeaderSeenShortMinutes(int minutes) {
    return 'Vu il y a $minutes min';
  }

  @override
  String roomHeaderSeenShortToday(String time) {
    return 'Vu à $time';
  }

  @override
  String roomHeaderSeenShortYesterday(String time) {
    return 'Vu hier $time';
  }

  @override
  String roomHeaderSeenShortDate(String date) {
    return 'Vu le $date';
  }

  @override
  String get settingsHubTitle => 'Réglages';

  @override
  String get settingsHubAccountHintAdult =>
      'Profil, famille, comptes associés et confidentialité';

  @override
  String get settingsHubAccountHintChild =>
      'Profil, confidentialité et tes adultes';

  @override
  String get settingsHubSectionGeneral => 'Général';

  @override
  String get settingsHubSectionNotifications => 'Notifications';

  @override
  String get settingsHubSectionCalls => 'Appels';

  @override
  String get settingsHubSectionAppearance => 'Apparence';

  @override
  String get settingsHubSectionCompanions => 'Compagnons';

  @override
  String get settingsHubSectionChats => 'Discussions';

  @override
  String get settingsHubSectionHelp => 'Aide et mentions légales';

  @override
  String get settingsHubSectionAdvanced => 'Avancé';

  @override
  String get settingsHubLanguage => 'Langue';

  @override
  String get settingsHubCheckForUpdates => 'Rechercher des mises à jour';

  @override
  String get settingsHubUpdateAvailable => 'Mise à jour disponible';

  @override
  String get settingsHubShowLinkUrls => 'Afficher l\'adresse des liens';

  @override
  String get settingsHubShowLinkUrlsSubtitle =>
      'Affiche l\'adresse à côté de chaque aperçu';

  @override
  String get settingsHubPresenceDots => 'Afficher qui est en ligne';

  @override
  String get settingsHubPresenceDotsSubtitle =>
      'La pastille sur les photos de profil';

  @override
  String get settingsHubPush => 'Notifications push';

  @override
  String get settingsHubPushSubtitle => 'Nouveaux messages, appels et demandes';

  @override
  String get settingsHubGameReminders => 'Rappel de jeu quotidien';

  @override
  String get settingsHubGameRemindersSubtitle =>
      'Un petit rappel à midi si tu n\'as pas joué';

  @override
  String get settingsHubFriendActivity => 'Activité des amis';

  @override
  String get settingsHubFriendActivitySubtitle =>
      'Moments forts, points et résultats de tes amis';

  @override
  String get settingsHubMenuBar => 'Icône dans la barre des menus';

  @override
  String get settingsHubMenuBarSubtitle =>
      'Affiche le nombre de non-lus dans la barre des menus';

  @override
  String get settingsHubCallStats => 'Afficher les statistiques d\'appel';

  @override
  String get settingsHubCallStatsSubtitle =>
      'Résolution, débit et ping pendant les appels';

  @override
  String get settingsHubTheme => 'Thème';

  @override
  String get settingsHubAppIcon => 'Icône de l\'app';

  @override
  String get settingsHubGlass => 'Verre';

  @override
  String get settingsHubNavigation => 'Navigation';

  @override
  String get settingsHubMotion => 'Animations';

  @override
  String get settingsHubChatList => 'Liste des discussions';

  @override
  String get settingsHubChatStyle => 'Style des discussions';

  @override
  String get settingsHubBubbleStyle => 'Style des bulles';

  @override
  String get settingsHubSpeakerColors => 'Couleurs des membres';

  @override
  String get settingsHubReplyStyle => 'Style des réponses';

  @override
  String get settingsHubPrivacyPolicy => 'Politique de confidentialité';

  @override
  String get settingsHubTerms => 'Conditions d\'utilisation';

  @override
  String get settingsHubLicence => 'Licence';

  @override
  String get settingsHubServer => 'Serveur';

  @override
  String get settingsHubLayoutRows => 'Lignes';

  @override
  String get settingsHubLayoutCards => 'Cartes';

  @override
  String get settingsHubLayoutGrid => 'Grille';

  @override
  String get settingsHubNavTabBar => 'Barre d\'onglets';

  @override
  String settingsHubThemeAuto(String name) {
    return 'Auto · $name';
  }

  @override
  String get chatListPageRowsSub =>
      'Un visage, un nom et le dernier message, comme dans Messages.';

  @override
  String get chatListPageCardsSub =>
      'Chaque salon dans sa propre carte, chaque détail affiché.';

  @override
  String get chatListPageGridSub =>
      'Deux colonnes de tuiles. Plus de salons d\'un coup d\'œil.';

  @override
  String get chatListPageLayoutHeader => 'Disposition';

  @override
  String get chatListPageFiltersHeader => 'Filtres';

  @override
  String get chatListPageChips => 'Pastilles';

  @override
  String get chatListPageChipsSub =>
      'Une rangée de filtres, toujours à portée de doigt.';

  @override
  String get chatListPageButton => 'Bouton';

  @override
  String get chatListPageButtonSub =>
      'Un bouton qui ouvre les filtres quand tu veux.';

  @override
  String get chatStylePageFooter =>
      'Comment l\'en-tête et le champ de message sont dessinés.';

  @override
  String get chatStyleClassicSub =>
      'Un en-tête plein et un champ de message à plat.';

  @override
  String get chatStyleCompactSub =>
      'Des commandes givrées flottent sur la discussion.';

  @override
  String get bubbleTailedSub =>
      'Une queue sur le dernier message de chaque série, comme dans Messages.';

  @override
  String get bubbleSoftSub => 'Pas de queue. La série tient par ses coins.';

  @override
  String get bubblePillSub => 'Des capsules bien rondes pour chaque message.';

  @override
  String get bubbleSlabSub => 'Épaules carrées : nettes et assumées.';

  @override
  String get replyStylePageFooter =>
      'Comment une réponse montre le message auquel elle répond.';

  @override
  String get replyClassicSub =>
      'Une citation teintée au-dessus du message, façon WhatsApp.';

  @override
  String get replyPhantomSub =>
      'Un fantôme de l\'original flotte au-dessus, relié par une courbe.';

  @override
  String get replyStickySub => 'Une petite carte inclinée accrochée au coin.';

  @override
  String get replyComicSub => 'Une mini-bulle avec une queue de BD.';

  @override
  String get motionMatchDevice => 'Comme l\'appareil';

  @override
  String get motionMatchDeviceCalmSub =>
      'Ton appareil demande de réduire les animations.';

  @override
  String get motionMatchDeviceFullSub =>
      'Ton appareil autorise les animations.';

  @override
  String get motionFullSub => 'Chaque rebond, dérive et fioriture.';

  @override
  String get motionCalmSub =>
      'La décoration reste immobile. Le reste fonctionne pareil.';

  @override
  String get navigationPageFooter =>
      'Comment passer d\'un onglet à l\'autre, et lesquels la barre affiche.';

  @override
  String get navTabBarSub => 'Toujours visible, un toucher pour aller partout.';

  @override
  String get navOrbSub =>
      'Maintiens et glisse depuis le coin. Un geste qu\'on apprivoise.';

  @override
  String get languageSystemLabel => 'Langue de l\'appareil';

  @override
  String get languagePageFooter =>
      'Menus et messages de l\'app. Les discussions restent dans la langue de chacun.';

  @override
  String get speakerPageFooter =>
      'Repère qui parle d\'un coup d\'œil dans les groupes.';

  @override
  String get speakerOffSub => 'Tout le monde écrit de la même encre.';

  @override
  String get speakerNamesSub =>
      'Chacun garde une couleur sur son nom et son visage.';

  @override
  String get speakerBubblesSub =>
      'Leur couleur passe aussi dans leurs messages.';

  @override
  String get themePageAutoFooter =>
      'Les thèmes clairs servent en mode clair, les sombres en mode sombre.';

  @override
  String get themePageLightMode => 'Mode clair';

  @override
  String get themePageDarkMode => 'Mode sombre';

  @override
  String get themePageEssentials => 'Essentiels';

  @override
  String get themePageEssentialsFooter => 'Calmes et natifs, en cinq couleurs.';

  @override
  String get themePageCharacters => 'Caractères';

  @override
  String get themePageCharactersFooter =>
      'La même disposition, avec sa propre personnalité. Maintiens un thème pour l\'aperçu.';

  @override
  String get themePageLightBadge => 'Clair';

  @override
  String get themePageDarkBadge => 'Sombre';

  @override
  String get themePageInUse => 'Utilisé';

  @override
  String get themePageUseLight => 'Utiliser en mode clair';

  @override
  String get themePageUseDark => 'Utiliser en mode sombre';

  @override
  String themePageUse(String name) {
    return 'Utiliser $name';
  }

  @override
  String get acctActionPending => 'En attente';

  @override
  String get chatSwipePin => 'Épingler';

  @override
  String get chatSwipeUnpin => 'Désépingler';

  @override
  String get chatSwipeMute => 'Silence';

  @override
  String get chatSwipeUnmute => 'Réactiver';

  @override
  String get chatSwipeArchive => 'Archiver';

  @override
  String get chatSwipeUnarchive => 'Désarchiver';

  @override
  String get archivedChatsSearchHint =>
      'Rechercher dans les discussions archivées';

  @override
  String archivedChatsUnreadLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions en attente',
      one: '$count discussion en attente',
    );
    return '$_temp0';
  }

  @override
  String get archivedChatsAllRead => 'Tout est lu';

  @override
  String get archivedChatsSectionRead => 'Lues';

  @override
  String get archivedChatsNoMatch => 'Aucune discussion archivée ne correspond';

  @override
  String archivedChatsFolderLabelUnread(int count, int unread) {
    return 'discussions archivées ($count), $unread non lues';
  }

  @override
  String get appearanceMatchDeviceSubtitle =>
      'Clair le jour, sombre la nuit, comme votre téléphone';

  @override
  String get appearanceOneThemeSubtitle => 'Le même style toute la journée';

  @override
  String get riName => 'Nom';

  @override
  String get riDescription => 'Description';

  @override
  String get riVisibility => 'Qui peut le trouver';

  @override
  String get riPublic => 'Public';

  @override
  String get riPublicSub => 'Tout le monde peut le trouver dans Découvrir';

  @override
  String get riPrivate => 'Privé';

  @override
  String get riPrivateSub => 'Seules les personnes invitées peuvent rejoindre';

  @override
  String get riMessageLife => 'Les messages disparaissent après';

  @override
  String get riPassword => 'Mot de passe';

  @override
  String get riRemovePassword => 'Supprimer le mot de passe';

  @override
  String get riSetPassword => 'Définir le mot de passe';

  @override
  String get riSharedContent => 'Contenu partagé';

  @override
  String riMembers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count membres',
      one: '1 membre',
    );
    return '$_temp0';
  }

  @override
  String riInvited(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count invités',
      one: '1 invité',
    );
    return '$_temp0';
  }

  @override
  String get riWithdraw => 'Retirer';

  @override
  String get riNotifications => 'Notifications';

  @override
  String get riTranslation => 'Traduction';

  @override
  String get riNameColours => 'Couleurs des noms';

  @override
  String get riYouSuggested => 'Vous avez suggéré';

  @override
  String get riTakeBack => 'Annuler';

  @override
  String get riLeaveRoom => 'Quitter le salon';

  @override
  String get riLeaving => 'Départ…';

  @override
  String get riDeleteRoom => 'Supprimer le salon';

  @override
  String get riDeleting => 'Suppression…';

  @override
  String get riEndConversation => 'Mettre fin à la conversation';

  @override
  String get riEnding => 'Fin en cours…';

  @override
  String get riActionCall => 'Appeler';

  @override
  String get riActionVideo => 'Vidéo';

  @override
  String get riActionMute => 'Silence';

  @override
  String get riActionUnmute => 'Réactiver';

  @override
  String get riActionMedia => 'Médias';

  @override
  String get riActionAdd => 'Ajouter';

  @override
  String get roomHeaderStatusTyping => 'Écrit…';

  @override
  String get glassScreenLead => 'Ce qui transparaît de l’arrière-plan.';

  @override
  String get transcriptDayToday => 'Aujourd’hui';

  @override
  String get acctRowDevices => 'Appareils';

  @override
  String get acctThisDevice => 'Cet appareil';

  @override
  String get acctRemove => 'Retirer';

  @override
  String get acctRemoveDeviceTitle => 'Retirer cet appareil ?';

  @override
  String get acctRemoveAllTitle => 'Retirer tous les autres appareils ?';

  @override
  String get acctRemoveAll => 'Tout retirer';

  @override
  String get acctActiveNow => 'Actif maintenant';

  @override
  String get acctLoading => 'Chargement…';

  @override
  String get acctDevicesLoadFailed => 'Impossible de charger vos appareils.';

  @override
  String get acctNoNotifications =>
      'Les notifications n’arrivent pas sur celui-ci';

  @override
  String get acctBlockedEmpty => 'Vous n’avez bloqué personne.';

  @override
  String get acctUnblock => 'Débloquer';

  @override
  String get pvSubtitle =>
      'Choisissez ce que les autres voient et comment ils peuvent vous joindre.';

  @override
  String get pvSectionProfile => 'Profil';

  @override
  String get pvSectionMessages => 'Messages';

  @override
  String get pvSectionPeople => 'Personnes';

  @override
  String get pvSectionFeed => 'Fil';

  @override
  String get pvAvatar => 'Photo de profil';

  @override
  String get pvAvatarDesc => 'Qui peut voir votre photo';

  @override
  String get pvOnline => 'Statut en ligne';

  @override
  String get pvOnlineDesc => 'Si vous apparaissez actif en ce moment';

  @override
  String get pvLastSeen => 'Vu pour la dernière fois';

  @override
  String get pvLastSeenDesc => 'Quand vous étiez là pour la dernière fois';

  @override
  String get pvSendReceipts => 'Envoyer les accusés de lecture';

  @override
  String get pvSendReceiptsDesc =>
      'Permet aux autres de voir quand vous avez lu leurs messages';

  @override
  String get pvGenerateLinkPreviews => 'Générer des aperçus de liens';

  @override
  String get pvGenerateLinkPreviewsDesc =>
      'Votre appareil charge la page une fois et envoie l’aperçu avec le lien. Désactivé, les liens partent sans aperçu.';

  @override
  String get pvShowReceipts => 'Afficher les accusés de lecture';

  @override
  String get pvShowReceiptsDesc => 'Voir qui a lu vos messages';

  @override
  String get pvShowReceiptsHint =>
      'Seules les personnes qui envoient des accusés de lecture sont comptées.';

  @override
  String get pvFriendRequests => 'Demandes d’ami';

  @override
  String get pvFriendRequestsDesc => 'Qui peut vous envoyer des demandes';

  @override
  String get pvSupervisedTitle => 'Vos adultes choisissent ces réglages';

  @override
  String get pvEveryone => 'Tout le monde';

  @override
  String get pvFriends => 'Amis';

  @override
  String get pvNobody => 'Personne';

  @override
  String get pvOn => 'Activé';

  @override
  String get pvOff => 'Désactivé';

  @override
  String get pvAnyone => 'N’importe qui';

  @override
  String get pvHighlights => 'Mes moments forts';

  @override
  String get pvHighlightsDesc =>
      'Si vos photos et vidéos apparaissent sur les tableaux de vos amis du jour';

  @override
  String get pvPuzzle => 'Mon score au puzzle';

  @override
  String get pvPuzzleDesc =>
      'Si vos amis voient votre résultat au puzzle du jour';

  @override
  String get pvPast => 'Mon historique';

  @override
  String get pvPastDesc =>
      'Aujourd’hui est toujours partagé avec vos amis. Ceci ouvre tout ce qui précède';

  @override
  String get pvPoints => 'Mes points';

  @override
  String get pvPointsDesc =>
      'Si les points que vous enregistrez apparaissent sur les tableaux de vos amis';

  @override
  String get roomColorsPageTitle => 'Qui est qui';

  @override
  String get roomColorsPageHeader => 'La couleur dans laquelle chacun parle';

  @override
  String get roomColorsAuto => 'Automatique';

  @override
  String get roomColorsReset => 'Revenir en automatique';

  @override
  String get roomColorsOffFooter =>
      'Les couleurs des membres sont désactivées. Les activer ici les active dans tous les salons.';

  @override
  String roomColorsSharedWith(String name) {
    return 'Partagée avec $name';
  }

  @override
  String get settingsScreenValueReplyQuote => 'Citation';

  @override
  String get replyQuoteSub =>
      'L’original s’affiche en haut de la réponse, dans sa bulle.';

  @override
  String get riTabMedia => 'Photos et vidéos';

  @override
  String get riTabFiles => 'Fichiers';

  @override
  String get riTabVoice => 'Messages vocaux';

  @override
  String get riTabLinks => 'Liens';

  @override
  String get riTabSaved => 'Enregistrés';

  @override
  String get riNone => 'Aucun';

  @override
  String get riSavedNote =>
      'Vous seul voyez ce que vous enregistrez. Un message épinglé, c’est l’inverse : tout le salon le voit.';

  @override
  String get riOwnerNote =>
      'La médaille désigne la personne qui a créé ce salon.';

  @override
  String get famPair => 'Associer';

  @override
  String get famRelease => 'Libérer';

  @override
  String get famSettings => 'Réglages';

  @override
  String get famAddChild => 'Ajouter un enfant';

  @override
  String get famEmptyTitle => 'Pas encore d’enfant';

  @override
  String get famOnlineNow => 'En ligne';

  @override
  String get famNotPaired => 'Pas encore associé';

  @override
  String get famJustNow => 'À l’instant';

  @override
  String get apprEmptyTitle => 'Rien en attente';

  @override
  String get apprEmptySub => 'Vous êtes à jour.';

  @override
  String get apprNotYet => 'Pas encore';

  @override
  String get apprAllow => 'Autoriser';

  @override
  String get compGeneral => 'Général';

  @override
  String get compStorage => 'Stockage';

  @override
  String get compTranslateInto => 'Traduire en';

  @override
  String get compBrain => 'Cerveau';

  @override
  String laUnlinkProvider(String provider) {
    return 'Dissocier $provider';
  }

  @override
  String laLinkProvider(String provider) {
    return 'Associer $provider';
  }

  @override
  String get laUnlink => 'Dissocier';

  @override
  String get laLink => 'Associer';

  @override
  String get laLinked => 'Associé';

  @override
  String get laNotLinked => 'Non associé';

  @override
  String rdSignOut(String name) {
    return 'Déconnecter $name';
  }

  @override
  String get rpContinue => 'Continuer';

  @override
  String get rpCopy => 'Copier';

  @override
  String get rpSaved => 'Je les ai enregistrés';

  @override
  String get rpBack => 'Retour';

  @override
  String get rpKeep => 'Pas maintenant, garder ma phrase actuelle';

  @override
  String get childSetupHeadingIos => 'Qui est-ce ?';

  @override
  String get childPairTitleIos => 'Coucou !';

  @override
  String get childPairBackIos => 'Retour à la connexion';

  @override
  String get gamesHubTitle => 'Classement';

  @override
  String get gamesHubSubtitle =>
      'Les gagnants du jour. De nouveaux puzzles chaque jour.';

  @override
  String get gameTellFriendsMessage =>
      'Ils recevront une notification avec ce résultat. L’envoi n’est possible qu’une fois.';

  @override
  String get deviceLoginScanTitleIos => 'Scanner pour se connecter';

  @override
  String get deviceLoginConfirmTitleIos => 'Se connecter sur cet appareil ?';

  @override
  String get socialHeroCreateIos => 'Presque fini';

  @override
  String get socialHeroLinkIos => 'Bon retour';

  @override
  String socialSignInLinkIos(String provider) {
    return 'Se connecter et lier $provider';
  }

  @override
  String get serverTitleIos => 'Serveur';

  @override
  String get serverOnboardingTitleIos => 'Choisissez un serveur';

  @override
  String get approvalGateAskIos => 'Demander';

  @override
  String get friendRequestDraftIntroOutgoingSentence =>
      'Envoie quelques lignes. Cette personne peut accepter ou refuser.';

  @override
  String get requestDeclineIos => 'Refuser';

  @override
  String get joinRequestAllowIos => 'Accepter';

  @override
  String get changeRequestUseIos => 'Appliquer';

  @override
  String get settingsSearchHint => 'Rechercher dans les réglages';

  @override
  String settingsSearchNoResults(String query) {
    return 'Aucun résultat pour « $query »';
  }

  @override
  String get settingsSearchAccount => 'Compte';

  @override
  String get settingsHubDiagnostics => 'Diagnostic';

  @override
  String get settingsHubDiagnosticsSubtitle =>
      'Journaux pour le dépannage et les signalements';

  @override
  String get settingsHubAdvancedFooter =>
      'Pour le dépannage et l’auto-hébergement. Rien ici n’est utile au quotidien.';

  @override
  String get settingsSearchKwLanguage => 'langue, traduction, région';

  @override
  String get settingsSearchKwUpdates => 'mise à jour, version, nouvelle';

  @override
  String get settingsSearchKwLinks => 'liens, url, adresse, aperçu';

  @override
  String get settingsSearchKwPresence =>
      'en ligne, présence, statut, pastille, actif, vert';

  @override
  String get settingsSearchKwAutoplay => 'gif, animation, lecture automatique';

  @override
  String get settingsSearchKwStickers => 'autocollants, emoji, suggestions';

  @override
  String get settingsSearchKwPush => 'notifications, alertes, son';

  @override
  String get settingsSearchKwGames => 'jeux, rappel, quotidien';

  @override
  String get settingsSearchKwFriends => 'amis, activité, points';

  @override
  String get settingsSearchKwVideo => 'vidéo, appel, qualité, caméra';

  @override
  String get settingsSearchKwStats => 'statistiques, réseau, ping, débogage';

  @override
  String get settingsSearchKwTheme => 'thème, sombre, clair, couleurs, nuit';

  @override
  String get settingsSearchKwIcon => 'icône, logo, écran d’accueil';

  @override
  String get settingsSearchKwGlass => 'verre, flou, givré, transparence';

  @override
  String get settingsSearchKwNavigation => 'barre d’onglets, navigation, menu';

  @override
  String get settingsSearchKwMotion =>
      'mouvement, animation, réduire les animations';

  @override
  String get settingsSearchKwCompanions => 'ia, assistant, traduire, modèle';

  @override
  String get settingsSearchKwChatList =>
      'liste des discussions, lignes, cartes, grille';

  @override
  String get settingsSearchKwChatStyle => 'style, compact, classique';

  @override
  String get settingsSearchKwBubbles => 'bulles, messages, forme';

  @override
  String get settingsSearchKwSpeakers => 'noms, couleurs, groupes';

  @override
  String get settingsSearchKwReply => 'réponse, citation, fil';

  @override
  String get settingsSearchKwReport => 'bug, problème, avis, aide';

  @override
  String get settingsSearchKwLegal =>
      'confidentialité, conditions, légal, licence';

  @override
  String get settingsSearchKwServer =>
      'serveur, auto-hébergé, url, développeur';

  @override
  String get settingsSearchKwDiagnostics =>
      'diagnostic, journaux, débogage, développeur';

  @override
  String get settingsSearchKwPrivacy =>
      'confidentialité, visibilité, vu, accusés de lecture';

  @override
  String get settingsSearchKwBlocked => 'bloqués, bloquer';

  @override
  String get settingsSearchKwDevices => 'appareils, sessions, déconnexion';

  @override
  String get settingsSearchKwLinked => 'apple, google, connexion';

  @override
  String get settingsSearchKwRecovery =>
      'phrase de récupération, mot de passe, sauvegarde';

  @override
  String get settingsSearchKwFamily => 'famille, enfant, parent, approbations';

  @override
  String get settingsSearchKwAccount =>
      'compte, déconnexion, supprimer, e-mail';

  @override
  String get childPolicyScreenContactStateAllowedTalking => 'En contact';

  @override
  String get childPolicyScreenContactStateTalking => 'Approuvé';

  @override
  String get childPolicyScreenContactStateAllowedNotAdded =>
      'Pas encore ajouté';

  @override
  String get profileScreenSignOutConfirmTitle =>
      'Te déconnecter sur cet appareil ?';

  @override
  String get profileScreenDeleteAccountConfirmTitle => 'Supprimer ton compte ?';

  @override
  String get profileScreenDeleteAccountConfirmBody =>
      'Tes messages, photos, salons et amis disparaissent, et ton nom d’utilisateur est libéré pour quelqu’un d’autre.';

  @override
  String get glassPresetNameFrosted => 'Givré';

  @override
  String get glassPresetNameClear => 'Transparent';

  @override
  String settingsScreenDiagnosticsCountdown(int count) {
    return 'Diagnostic dans $count…';
  }

  @override
  String pairingCodeTitlePair(String name) {
    return 'Jumeler $name';
  }

  @override
  String pairingCodeTitleRelease(String name) {
    return 'Libérer $name';
  }

  @override
  String archivedChatsSheetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions',
      one: '$count discussion',
    );
    return '$_temp0';
  }

  @override
  String pinnedListSheetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages',
      one: '$count message',
    );
    return '$_temp0';
  }

  @override
  String get voiceRecorderScreenTitle => 'Message vocal';

  @override
  String get chatTargetSearchHint => 'Rechercher';

  @override
  String get marloweBrainTierSwiftDetail =>
      'Réponses rapides, le téléchargement le plus léger';

  @override
  String get marloweBrainTierBalancedDetail =>
      'Un bon équilibre entre vitesse et profondeur';

  @override
  String get marloweBrainTierDeepDetail =>
      'Le plus réfléchi, demande le plus d\'espace';

  @override
  String get reportFactDeviceId => 'ID de l’appareil';

  @override
  String get reportFactUserId => 'ID utilisateur';

  @override
  String get reportFactUsername => 'Nom d’utilisateur';

  @override
  String get reportFactApp => 'App';

  @override
  String get reportFactDevice => 'Appareil';

  @override
  String get reportFactSystem => 'Système';

  @override
  String get reportFactDisplay => 'Écran';

  @override
  String get reportFactAppLanguage => 'Langue de l’app';

  @override
  String get reportFactSystemLocale => 'Région du système';

  @override
  String get reportFactLog => 'Journal';

  @override
  String reportFactLogValue(int count) {
    return '$count événements joints';
  }

  @override
  String reportProblemScreenshotN(int n) {
    return 'Capture $n';
  }

  @override
  String reportProblemRemoveScreenshot(int n) {
    return 'Retirer la capture $n';
  }

  @override
  String get reportFactLanguageFromSystem => 'du système';

  @override
  String get reportFactLanguageChosen => 'choisie';

  @override
  String get pageSectionSeeAll => 'Tout voir';

  @override
  String get discoverScreenSeeAllFriendsSemanticLabel => 'Voir tous les amis';

  @override
  String get discoverScreenSeeAllRoomsSemanticLabel => 'Voir tous tes salons';

  @override
  String groupCallScreenRingingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels en cours',
      one: '$count appel en cours',
    );
    return '$_temp0';
  }

  @override
  String photoChromeWhenToday(String time) {
    return 'Aujourd’hui à $time';
  }

  @override
  String photoChromeWhenYesterday(String time) {
    return 'Hier à $time';
  }

  @override
  String photoChromeWhenDate(String date, String time) {
    return '$date à $time';
  }

  @override
  String get photoChromeSaved => 'Enregistré';

  @override
  String get photoChromeSaveFailed => 'Impossible d’enregistrer';

  @override
  String get photoChromeShareFailed => 'Impossible de partager';

  @override
  String photoChromeForwarded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Transféré dans $count discussions',
      one: 'Transféré',
    );
    return '$_temp0';
  }

  @override
  String get photoChromeForwardFailed => 'Impossible de transférer';

  @override
  String get photoChromeDeleteFailed => 'Impossible de supprimer';

  @override
  String get photoChromeDeleteBody =>
      'Ça le supprime pour tout le monde dans ce salon. C’est irréversible.';

  @override
  String get roomContentMonthThis => 'Ce mois-ci';

  @override
  String get roomContentMonthLast => 'Le mois dernier';

  @override
  String get leaderboardOverall => 'Aujourd\'hui';

  @override
  String get leaderboardFooter =>
      '1 point par puzzle résolu aujourd\'hui. En cas d\'égalité, celui qui a fini premier le plus souvent passe devant. Toujours à égalité ? Vous partagez la place, par ordre alphabétique.';

  @override
  String get leaderboardNotPlayed => 'Pas encore joué';

  @override
  String get leaderboardPlay => 'Jouer';

  @override
  String get leaderboardEmptyTitle => 'Pas encore de scores aujourd\'hui';

  @override
  String get leaderboardEmptyBody =>
      'Résous un puzzle et tu seras premier au classement.';

  @override
  String get pointComposerPickFirst => 'Choisis d\'abord en haut';

  @override
  String get momentStoryNext => 'Suivant';

  @override
  String get momentStoryPrevious => 'Précédent';

  @override
  String leaderboardSolved(int solved, int total) {
    String _temp0 = intl.Intl.pluralLogic(
      solved,
      locale: localeName,
      other: '$solved sur $total résolus',
      one: '1 sur $total résolu',
      zero: 'Rien de résolu',
    );
    return '$_temp0';
  }

  @override
  String leaderboardWins(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count victoires',
      one: '1 victoire',
    );
    return '$_temp0';
  }

  @override
  String leaderboardEmptyAction(String game) {
    return 'Jouer : $game';
  }

  @override
  String get diagCatApi => 'Appels serveur';

  @override
  String get diagCatConnection => 'Connexion';

  @override
  String get diagCatDevice => 'Appareil';

  @override
  String get diagCatError => 'Erreurs';

  @override
  String get diagCatFrame => 'Images lentes';

  @override
  String get diagCatLayout => 'Mise en page';

  @override
  String get diagCatLifecycle => 'État de l\'app';

  @override
  String get diagCatLog => 'Journal';

  @override
  String get diagCatNav => 'Navigation';

  @override
  String get diagCatNetwork => 'Réseau';

  @override
  String get diagCatSubscription => 'Mises à jour en direct';

  @override
  String get diagSevTrace => 'Trace';

  @override
  String get diagSevDebug => 'Débogage';

  @override
  String get diagSevInfo => 'Info';

  @override
  String get diagSevWarning => 'Avertissement';

  @override
  String get diagSevError => 'Erreur';

  @override
  String get diagAll => 'Tout';

  @override
  String get diagSearchHint => 'Rechercher nom, détail, contenu';

  @override
  String get diagSummaryCopied => 'Résumé copié';

  @override
  String get diagShareLog => 'Partager le journal';

  @override
  String get diagCopySummary => 'Copier le résumé';

  @override
  String get diagDeleteAll => 'Tout supprimer';

  @override
  String get diagUndo => 'Annuler';

  @override
  String get diagDeleteLogTitle => 'Supprimer tout le journal ?';

  @override
  String get diagDeleteLogBody =>
      'Tous les événements enregistrés jusqu\'ici disparaissent, ainsi que le journal de la session précédente. Ce qui se passe ensuite est enregistré comme d\'habitude.';

  @override
  String get diagDelete => 'Supprimer';

  @override
  String get diagLogDeleted => 'Journal supprimé';

  @override
  String get diagFilter => 'Filtrer';

  @override
  String get diagMore => 'Plus';

  @override
  String get diagLatest => 'Récents';

  @override
  String get diagJumpToLatest => 'Aller aux plus récents';

  @override
  String get diagPaused => 'en pause';

  @override
  String get diagPreparingLog => 'préparation du journal…';

  @override
  String get diagEmptyNothingTitle => 'Rien d\'enregistré pour l\'instant';

  @override
  String get diagEmptyNothingHint =>
      'Utilise l\'app un instant et les événements apparaîtront ici.';

  @override
  String get diagEmptyHiddenTitle =>
      'Seulement des événements masqués pour l\'instant';

  @override
  String get diagEmptyHiddenHint =>
      'Touche une pastille grisée ci-dessus pour la voir, ou appuie longuement pour la remettre dans Tout.';

  @override
  String get diagEmptyNoMatchTitle => 'Aucun événement ne correspond';

  @override
  String get diagEmptyNoMatchHint =>
      'Touche Tout ci-dessus pour retirer le filtre.';

  @override
  String get diagApply => 'Appliquer';

  @override
  String get diagMinSeverity => 'Gravité minimale';

  @override
  String get diagEverything => 'Tout';

  @override
  String get diagHiddenFromAllHeader => 'Masqués dans Tout';

  @override
  String get diagHiddenFromAllFooter =>
      'Exclus de Tout tant qu\'ils ne sont pas choisis dans la rangée de pastilles. Un appui long sur une pastille fait la même chose.';

  @override
  String get diagCollapseRepeats => 'Regrouper les répétitions';

  @override
  String get diagCollapseRepeatsSubtitle =>
      'Regroupe une suite du même événement sur une ligne';

  @override
  String get diagResetFilter => 'Réinitialiser le filtre';

  @override
  String get diagBodyTruncated => 'Contenu tronqué à la capture';

  @override
  String get diagCopyEvent => 'Copier l\'événement';

  @override
  String get diagEventCopied => 'Événement copié';

  @override
  String diagHiddenFromAll(String category) {
    return '$category masqué dans Tout';
  }

  @override
  String diagBackInAll(String category) {
    return '$category de retour dans Tout';
  }

  @override
  String diagChipSemanticLabel(String category, int count) {
    return '$category, $count';
  }

  @override
  String diagChipHiddenSemanticLabel(String category, int count) {
    return '$category, $count, masqué dans Tout';
  }

  @override
  String diagEventCount(int shown, int total) {
    return '$shown sur $total événements';
  }

  @override
  String diagDropped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count événements antérieurs abandonnés, le journal commence en cours de route',
      one:
          '$count événement antérieur abandonné, le journal commence en cours de route',
    );
    return '$_temp0';
  }

  @override
  String diagRepeatSpan(int count, String seconds) {
    return '×$count en $seconds s';
  }

  @override
  String roomContentTabSemantic(String count, String label) {
    return '$label, $count éléments';
  }

  @override
  String get mapAppsTitle => 'Cartes';

  @override
  String get mapAppsChoose => 'Ouvrir le lieu dans';

  @override
  String get mapAppsRemember => 'Utiliser par défaut';

  @override
  String get mapAppsAskEveryTime => 'Toujours demander';

  @override
  String get mapAppsBrowser => 'Navigateur';

  @override
  String get mapAppsSubtitle => 'Choisissez où ouvrir les lieux partagés.';

  @override
  String get mapAppsUnavailable =>
      'Votre app de cartes par défaut est indisponible. Choisissez-en une autre.';

  @override
  String get mapAppsNoInstalled =>
      'Aucune app de cartes compatible trouvée. Vous pouvez utiliser le navigateur.';

  @override
  String get locationMapRecenter => 'Afficher la position';

  @override
  String get mapSourceSection => 'Positions partagées';

  @override
  String get mapSourceFooter =>
      'L\'apparence des positions partagées dans les discussions et en plein écran. OpenFreeMap est libre et gratuit, conçu à partir d\'OpenStreetMap.';

  @override
  String get mapSourceGoogleUnavailable =>
      'Google Maps n\'est pas disponible sur cet appareil, OpenFreeMap est donc utilisé.';

  @override
  String get locationMapTitleLive => 'Position en direct';

  @override
  String get locationMapTitlePinned => 'Position';

  @override
  String locationMapNameYou(String name) {
    return '$name (Vous)';
  }

  @override
  String get locationMapYou => 'Vous';

  @override
  String locationMapAway(String distance) {
    return 'à $distance';
  }

  @override
  String locationMapUpdatedAt(String time) {
    return 'Mis à jour à $time';
  }

  @override
  String get locationMapDirections => 'Itinéraire';

  @override
  String get locationMapShare => 'Partager';

  @override
  String get locationMapShowBoth => 'Vous montrer tous les deux';

  @override
  String get locationMapSettings => 'Réglages de la carte';

  @override
  String get mapStyleMap => 'Plan';

  @override
  String get mapStyleHybrid => 'Mixte';

  @override
  String get mapStyleSatellite => 'Satellite';

  @override
  String get mapTraffic => 'Trafic';

  @override
  String get mapShowMyLocation => 'Afficher ma position';

  @override
  String get mapStyleOpenFreeMapNote =>
      'Le satellite et le trafic viennent avec Plans d\'Apple ou Google Maps. Choisissez-les dans Réglages › Cartes.';

  @override
  String get locationSheetChoosePlace => 'Choisir un lieu';

  @override
  String get locationSheetChoosePlaceDetail =>
      'Recherchez ou déplacez la carte n\'importe où';

  @override
  String get locationPickerTitle => 'Envoyer une position';

  @override
  String get locationPickerSearch => 'Rechercher ou saisir une adresse';

  @override
  String get locationPickerSendThis => 'Envoyer cette position';

  @override
  String get locationPickerNearby => 'Lieux à proximité';

  @override
  String get locationPickerNoResults => 'Aucun lieu trouvé';

  @override
  String get locationPickerMyLocation => 'Aller à ma position';

  @override
  String get locationPickerMoving => 'Recherche de l\'adresse…';

  @override
  String get locationPickerShareLive => 'Partager la position en direct';

  @override
  String locationPickerAccurate(int meters) {
    return 'Précision de $meters m';
  }

  @override
  String liveLocationBannerOne(String name) {
    return '$name partage sa position en direct';
  }

  @override
  String get liveLocationBannerYou => 'Vous partagez votre position en direct';

  @override
  String liveLocationBannerMany(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes partagent leur position en direct',
      one: '$count personne partage sa position en direct',
    );
    return '$_temp0';
  }

  @override
  String liveLocationBannerUntil(String time) {
    return 'jusqu\'à $time';
  }

  @override
  String get liveLocationBannerView => 'Voir';

  @override
  String get liveLocationBannerSheetTitle => 'Positions en direct';

  @override
  String get mapOfmStyleHeader => 'Style OpenFreeMap';

  @override
  String get ofmStyleLiberty => 'Coloré';

  @override
  String get ofmStyleBright => 'Lumineux';

  @override
  String get ofmStylePositron => 'Clair';

  @override
  String get ofmStyleDark => 'Sombre';

  @override
  String get ofmStyleFiord => 'Bleu nuit';

  @override
  String get mapLiveRestartTitle => 'Continuer après un redémarrage';

  @override
  String get mapLiveRestartOn => 'Activé';

  @override
  String get mapLiveRestartOff => 'Désactivé';

  @override
  String get mapLiveRestartFooter =>
      'Un partage en direct ne reprend après un redémarrage ou la fermeture de l\'app que si la position est autorisée Toujours. Touchez pour le modifier dans les Réglages du téléphone.';

  @override
  String get interactionAnswersSearch =>
      'Rechercher des personnes ou des réponses';

  @override
  String get interactionFilterEmpty =>
      'Aucune réponse ne correspond à ce filtre.';

  @override
  String get interactionRetry => 'Réessayer';

  @override
  String get cameraEditorScreenCaptionHint => 'Ajouter une légende…';

  @override
  String get cameraEditorScreenCaptionViewOnceHint =>
      'Pas de légende sur les photos à vue unique';

  @override
  String get cameraEditorScreenAddFromCameraSemanticLabel =>
      'Prendre une autre photo';

  @override
  String cameraEditorScreenDiscardAllTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Supprimer $count photos ?',
      one: 'Supprimer cette photo ?',
    );
    return '$_temp0';
  }

  @override
  String get cameraEditorScreenDiscardAllBody =>
      'Vos retouches et légendes seront perdues.';

  @override
  String get cameraEditorScreenDiscardAllConfirm => 'Supprimer';

  @override
  String get galleryTrayRecentsTitle => 'Récents';

  @override
  String get galleryTrayBackToCameraLabel => 'Revenir à l’appareil photo';

  @override
  String get galleryTrayAllPhotosLabel => 'Toutes les photos';

  @override
  String get galleryTrayHandleLabel => 'Photos récentes';

  @override
  String get galleryTrayAllowPrompt => 'Voyez vos photos récentes ici';

  @override
  String get galleryTrayAllowButton => 'Autoriser';

  @override
  String get galleryTrayDeniedPrompt => 'L’accès aux photos est désactivé';

  @override
  String get galleryTraySettingsButton => 'Réglages';

  @override
  String get galleryTrayLimitedNote =>
      'Seules les photos autorisées sont affichées';

  @override
  String get galleryTrayManageButton => 'Gérer';

  @override
  String get galleryTrayEmpty => 'Aucune photo pour l’instant';

  @override
  String galleryTrayAddSelectedButton(int count) {
    return 'Ajouter ($count)';
  }

  @override
  String get galleryTrayCancelSelectionLabel => 'Annuler la sélection';

  @override
  String galleryTraySelectedTitle(int count) {
    return '$count sélectionnées';
  }

  @override
  String galleryTrayPhotoLabel(int index) {
    return 'Photo $index';
  }

  @override
  String get reactionLimitTitle => 'Tu as atteint la limite de réactions';

  @override
  String reactionLimitMessageBody(int limit) {
    return 'Par souci de rapidité, de santé mentale et pour laisser chaque emoji briller, tu peux ajouter jusqu’à $limit réactions à un message, pas une de plus. Retires-en une pour faire de la place.';
  }

  @override
  String reactionLimitHighlightBody(int limit) {
    return 'Dans les moments forts, chacun a droit à $limit réactions, pour que chacune garde du sens. Retires-en une pour faire de la place à une nouvelle préférée.';
  }

  @override
  String get reactionLimitDismiss => 'Compris';

  @override
  String get reactionPickerYoursLabel => 'Tes réactions';

  @override
  String reactionPickerTakeBackSemantic(String emoji) {
    return 'Retirer ta réaction $emoji';
  }

  @override
  String get momentCommentsTitle => 'Commentaires';

  @override
  String momentCommentsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count commentaires',
      one: '1 commentaire',
      zero: 'Commenter',
    );
    return '$_temp0';
  }

  @override
  String get momentCommentsEmptyTitle => 'Pas encore de commentaires';

  @override
  String get momentCommentsEmptyBody =>
      'Lance la conversation : quelques mots, un sticker ou un GIF.';

  @override
  String get momentCommentHint => 'Ajouter un commentaire…';

  @override
  String momentCommentReplyHint(String name) {
    return 'Répondre à $name…';
  }

  @override
  String momentCommentReplyingTo(String name) {
    return 'En réponse à $name';
  }

  @override
  String get momentCommentCancelReply => 'Annuler la réponse';

  @override
  String get momentCommentReply => 'Répondre';

  @override
  String momentCommentViewReplies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Voir $count réponses',
      one: 'Voir 1 réponse',
    );
    return '$_temp0';
  }

  @override
  String get momentCommentHideReplies => 'Masquer les réponses';

  @override
  String get momentCommentDelete => 'Supprimer le commentaire';

  @override
  String get momentCommentDeleteConfirm =>
      'Supprimer ce commentaire ? Ses réponses partiront aussi.';

  @override
  String get momentCommentDeleteConfirmButton => 'Supprimer';

  @override
  String get momentCommentSend => 'Envoyer';

  @override
  String get momentCommentExpressions => 'Stickers et GIF';

  @override
  String get momentCommentFailed =>
      'Impossible de publier ton commentaire. Réessaie.';

  @override
  String get momentCommentAuthorBadge => 'Auteur';

  @override
  String get momentCommentLike => 'J’aime';

  @override
  String get momentCommentStickerAlt => 'Sticker';

  @override
  String get momentCommentGifAlt => 'GIF';

  @override
  String get momentCommentPosted => 'Commentaire publié';

  @override
  String momentCommentsViewAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Voir les $count commentaires',
      one: 'Voir 1 commentaire',
    );
    return '$_temp0';
  }

  @override
  String momentReactorsSummary(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count autres personnes',
      one: '1 autre personne',
    );
    return '$name et $_temp0';
  }

  @override
  String get storageKindPhotos => 'Photos';

  @override
  String get storageKindVideos => 'Vidéos';

  @override
  String get storageKindVideoMessages => 'Notes vidéo';

  @override
  String get storageKindVoice => 'Messages vocaux';

  @override
  String get storageKindFiles => 'Fichiers';

  @override
  String get storageKindStickers => 'Stickers et GIF';

  @override
  String get storageKindChatHistory => 'Historique des discussions';

  @override
  String get storageKindOther => 'Autres';

  @override
  String get dataUsageKindCalls => 'Appels';

  @override
  String get dataStorageTitle => 'Données et stockage';

  @override
  String get settingsSearchKwDataStorage =>
      'stockage cache mémoire espace effacer vider télécharger téléchargement automatique données utilisation cellulaires mobile wifi enregistrer photos galerie storage';

  @override
  String get storageUsageTitle => 'Utilisation du stockage';

  @override
  String get dataUsageTitle => 'Utilisation des données';

  @override
  String get dataStorageAutoDownloadHeader =>
      'Téléchargement automatique des médias';

  @override
  String get dataStorageUsingCellular => 'Sur données cellulaires';

  @override
  String get dataStorageUsingWifi => 'En Wi-Fi';

  @override
  String get dataStorageNowTag => 'Actuel';

  @override
  String get autoDownloadReset => 'Réinitialiser le téléchargement automatique';

  @override
  String get autoDownloadResetTitle =>
      'Rétablir les réglages de téléchargement automatique par défaut ?';

  @override
  String get dataStorageSaveHeader => 'Enregistrer dans Photos';

  @override
  String get dataStorageSaveFooter =>
      'Enregistre automatiquement les nouvelles photos et vidéos de ces discussions dans ta photothèque.';

  @override
  String get dataStorageCallsHeader => 'Appels';

  @override
  String get dataStorageLessDataForCalls => 'Économiser les données en appel';

  @override
  String get dataStorageCallsFooter =>
      'Consomme moins de données sur les réseaux faibles ou limités, avec une qualité audio et vidéo un peu moindre.';

  @override
  String get dataStorageCallsNever => 'Jamais';

  @override
  String get dataStorageCallsCellular => 'En cellulaire';

  @override
  String get dataStorageCallsAlways => 'Toujours';

  @override
  String get dataStorageOff => 'Désactivé';

  @override
  String get dataStorageChatsPrivate => 'Discussions privées';

  @override
  String get dataStorageChatsGroups => 'Groupes';

  @override
  String get dataStorageChatsPublic => 'Salons publics';

  @override
  String get dataStorageNetCellular => 'Données cellulaires';

  @override
  String get dataStorageNetWifi => 'Wi-Fi';

  @override
  String get autoDownloadMaster => 'Téléchargement automatique des médias';

  @override
  String get autoDownloadUsageHeader => 'Consommation de données';

  @override
  String get autoDownloadPresetLow => 'Faible';

  @override
  String get autoDownloadPresetMedium => 'Moyen';

  @override
  String get autoDownloadPresetHigh => 'Élevé';

  @override
  String get autoDownloadCustomFooter =>
      'Tu as personnalisé ces réglages. Déplace le curseur pour revenir à un préréglage.';

  @override
  String get autoDownloadTypesHeader => 'Types de médias';

  @override
  String get autoDownloadVideosTitle => 'Vidéos et notes vidéo';

  @override
  String get autoDownloadVoiceFooter =>
      'Les messages vocaux et les stickers sont tout petits, ils se téléchargent donc toujours automatiquement.';

  @override
  String get autoDownloadAllChats => 'Toutes les discussions';

  @override
  String autoDownloadUpToIn(String size, String chats) {
    return 'Jusqu’à $size dans $chats';
  }

  @override
  String autoDownloadSummaryUpTo(String kind, String size) {
    return '$kind jusqu’à $size';
  }

  @override
  String get autoDownloadSummaryVoiceOnly => 'Messages vocaux uniquement';

  @override
  String get autoDownloadInHeader => 'Télécharger automatiquement dans';

  @override
  String get autoDownloadMaxSizeHeader => 'Taille maximale des fichiers';

  @override
  String autoDownloadMaxSizeVideoFooter(String size) {
    return 'Les vidéos jusqu’à $size se téléchargent automatiquement. Les plus lourdes attendent un appui.';
  }

  @override
  String autoDownloadMaxSizeFileFooter(String size) {
    return 'Les fichiers jusqu’à $size se téléchargent automatiquement. Les plus lourds attendent un appui.';
  }

  @override
  String get autoDownloadGateLoad => 'Télécharger la photo';

  @override
  String get saveToPhotosHeader => 'Enregistrer automatiquement';

  @override
  String get saveToPhotosFooter =>
      'Les nouvelles photos et vidéos reçues dans ces discussions sont ajoutées à ta photothèque dès leur téléchargement.';

  @override
  String get saveToPhotosMaxVideoHeader => 'Taille maximale des vidéos';

  @override
  String get saveToPhotosNoAccess =>
      'Autorise l’accès à la photothèque dans Réglages pour enregistrer automatiquement.';

  @override
  String get saveToPhotosPhotosAndVideos => 'Photos et vidéos';

  @override
  String get storageCalculating => 'Calcul en cours…';

  @override
  String storageShareOfFree(String percent) {
    return 'MonkeyHub utilise $percent de ton espace libre.';
  }

  @override
  String get storageEmpty => 'Rien en cache pour le moment.';

  @override
  String storageClearAllButton(String size) {
    return 'Vider tout le cache $size';
  }

  @override
  String storageClearSelectedButton(String size) {
    return 'Effacer la sélection $size';
  }

  @override
  String storageClearChatButton(String size) {
    return 'Vider le cache $size';
  }

  @override
  String get storageClearFooter =>
      'Tout reste dans le cloud et se télécharge à nouveau quand tu en as besoin.';

  @override
  String get storageClearAllTitle => 'Vider tout le cache ?';

  @override
  String get storageClearSelectedTitle => 'Effacer les éléments sélectionnés ?';

  @override
  String get storageClearBody =>
      'Tes messages restent. Les médias se téléchargent à nouveau quand tu les ouvres.';

  @override
  String storageClearConfirm(String size) {
    return 'Effacer $size';
  }

  @override
  String storageFreed(String size) {
    return '$size libérés';
  }

  @override
  String storageCleanupTitle(String size) {
    return 'Libérer $size';
  }

  @override
  String get storageCleanupSubtitle => 'Médias non ouverts depuis un mois';

  @override
  String get storageCleanupAction => 'Nettoyer';

  @override
  String get storageCleanupFooter =>
      'N’efface que les médias que personne n’a regardés depuis 30 jours. Messages enregistrés n’est jamais touché.';

  @override
  String get storageAutoRemoveHeader =>
      'Supprimer automatiquement les médias en cache';

  @override
  String get storageAutoRemoveFooter =>
      'Les médias que tu n’as pas ouverts depuis cette durée sont retirés de cet appareil pour libérer de l’espace. Ils restent dans le cloud, et Messages enregistrés est toujours conservé.';

  @override
  String get dataStorageKeepNever => 'Jamais';

  @override
  String get dataStorageKeepMonth => '1 mois';

  @override
  String get dataStorageKeepWeek => '1 semaine';

  @override
  String get dataStorageKeepDay => '1 jour';

  @override
  String get storageLimitHeader => 'Taille maximale du cache';

  @override
  String get storageLimitFooter =>
      'Si le cache dépasse cette taille, les médias ouverts il y a le plus longtemps sont supprimés en premier.';

  @override
  String get dataStorageLimitNone => 'Illimité';

  @override
  String get storageTabChats => 'Discussions';

  @override
  String get storageTabMedia => 'Médias';

  @override
  String get storageTabFiles => 'Fichiers';

  @override
  String get storageNoChats => 'Aucune discussion n’a encore rien en cache.';

  @override
  String get storageNoMedia => 'Aucune photo ni vidéo en cache pour l’instant.';

  @override
  String get storageNoFiles => 'Aucun fichier en cache pour l’instant.';

  @override
  String get storageOpenPhoto => 'Ouvrir la photo';

  @override
  String get storageOpenVideo => 'Ouvrir la vidéo';

  @override
  String get storageSelect => 'Sélectionner';

  @override
  String storageChatShare(String percent) {
    return 'Cette discussion utilise $percent de ton cache.';
  }

  @override
  String get storageChatUnknown => 'Discussion quittée';

  @override
  String dataUsageSince(String date) {
    return 'Depuis le $date';
  }

  @override
  String get dataUsageAll => 'Tous';

  @override
  String get dataUsageNothingYet => 'Rien n’a encore été compté sur ce réseau.';

  @override
  String get dataUsageTapHint =>
      'Touche une catégorie pour voir ce qui a été envoyé et reçu.';

  @override
  String get dataUsageSent => 'Envoyé';

  @override
  String get dataUsageReceived => 'Reçu';

  @override
  String get dataUsageTotalHeader => 'Utilisation réseau totale';

  @override
  String get dataUsageFootnote =>
      'Compte les médias et les appels. Les messages eux-mêmes sont minuscules et ne sont pas inclus.';

  @override
  String get dataUsageReset => 'Réinitialiser les statistiques';

  @override
  String get dataUsageResetTitle =>
      'Réinitialiser les statistiques d’utilisation des données ?';

  @override
  String get dataUsageResetBody => 'Le décompte repart de zéro maintenant.';

  @override
  String get storageKindCompanions => 'Compagnons';

  @override
  String get storageCompanionsNote =>
      'Les compagnons ne sont pas effacés avec le cache. Touchez-les pour gérer leurs téléchargements.';

  @override
  String storageCategoryCount(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count éléments, $size',
      one: '1 élément, $size',
    );
    return '$_temp0';
  }

  @override
  String get storageSelectAll => 'Tout sélectionner';

  @override
  String get storageDeselectAll => 'Tout désélectionner';

  @override
  String get storageCategoryEmpty =>
      'Rien de ce type n\'est en cache pour l\'instant.';

  @override
  String get storageChatHistoryFooter =>
      'Seule la copie sur cet appareil est supprimée. Les messages restent dans la discussion et se rechargent à la prochaine ouverture.';

  @override
  String get storageCategoryHint =>
      'Touchez une catégorie pour voir son contenu, ou son cercle pour l’exclure.';

  @override
  String storageChatRemovedNamed(String names) {
    return '$names · discussion supprimée';
  }

  @override
  String get streaksLabel => 'Séries';

  @override
  String get streakAtRiskFooter => 'Joue aujourd\'hui pour garder ta série.';

  @override
  String streakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Série de $count jours',
      one: 'Série de 1 jour',
    );
    return '$_temp0';
  }

  @override
  String recordsCheersMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'et $count autres',
      one: 'et 1 autre',
    );
    return '$_temp0';
  }

  @override
  String get recordsCheer => 'Applaudir';

  @override
  String get myStreaksLabel => 'Mes séries';

  @override
  String streakLongest(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '1 jour',
    );
    return 'Ta plus longue : $_temp0';
  }

  @override
  String get streaksEmpty => 'Personne n\'a encore de série ici.';

  @override
  String videoTooLargeSnack(String size) {
    return 'Les vidéos sont limitées à $size';
  }

  @override
  String videoShrinkPromptTitle(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count vidéos dépassent $size',
      one: 'Cette vidéo dépasse $size',
    );
    return '$_temp0';
  }

  @override
  String videoShrinkPromptBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Elles seront compressées pour tenir, attends-toi à une image bien moins nette.',
      one:
          'Elle sera compressée pour tenir, attends-toi à une image bien moins nette.',
    );
    return '$_temp0';
  }

  @override
  String get videoShrinkPromptAction => 'Compresser et envoyer';

  @override
  String get videoShrinkWorkingSnack => 'Compression de la vidéo…';

  @override
  String videoShrinkFailedSnack(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count vidéos sont trop longues pour tenir dans $size, même compressées',
      one: 'Trop longue pour tenir dans $size, même compressée',
    );
    return '$_temp0';
  }

  @override
  String photoHdOverCapSnack(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count photos dépassaient $size, elles sont parties en qualité standard',
      one: '1 photo dépassait $size, elle est partie en qualité standard',
    );
    return '$_temp0';
  }

  @override
  String videoShrinkSendSmallOnly(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'N’envoyer que les $count sous $size',
      one: 'N’envoyer que celle sous $size',
    );
    return '$_temp0';
  }

  @override
  String get kbdGroupGeneral => 'Général';

  @override
  String get kbdGroupNavigation => 'Navigation';

  @override
  String get kbdGroupChat => 'Dans une discussion';

  @override
  String get kbdGroupComposer => 'Rédaction';

  @override
  String get kbdGroupViewer => 'Photos et vidéos';

  @override
  String get kbdGroupCall => 'Appels';

  @override
  String get kbdCommandPalette => 'Rechercher des discussions et commandes';

  @override
  String get kbdShowShortcuts => 'Raccourcis clavier';

  @override
  String get kbdSearch => 'Rechercher';

  @override
  String get kbdNewChat => 'Nouvelle discussion';

  @override
  String get kbdSettings => 'Réglages';

  @override
  String get kbdBack => 'Revenir ou fermer';

  @override
  String kbdGoTo(String section) {
    return 'Aller à $section';
  }

  @override
  String get kbdNextChat => 'Discussion suivante';

  @override
  String get kbdPreviousChat => 'Discussion précédente';

  @override
  String get kbdNextUnread => 'Discussion non lue suivante';

  @override
  String get kbdCloseChat => 'Fermer la discussion';

  @override
  String get kbdRoomInfo => 'Infos de la discussion';

  @override
  String get kbdSearchInChat => 'Rechercher dans cette discussion';

  @override
  String get kbdJumpToLatest => 'Aller au dernier message';

  @override
  String get kbdAttach => 'Joindre des fichiers';

  @override
  String get kbdVoiceCall => 'Appel vocal';

  @override
  String get kbdVideoCall => 'Appel vidéo';

  @override
  String get kbdSend => 'Envoyer';

  @override
  String get kbdNewline => 'Nouvelle ligne';

  @override
  String get kbdEditLast => 'Modifier ton dernier message';

  @override
  String get kbdBold => 'Gras';

  @override
  String get kbdItalic => 'Italique';

  @override
  String get kbdUnderline => 'Souligné';

  @override
  String get kbdPasteMedia => 'Coller une photo ou un fichier';

  @override
  String get kbdEmoji => 'Emojis et stickers';

  @override
  String get kbdViewerPrevious => 'Précédent';

  @override
  String get kbdViewerNext => 'Suivant';

  @override
  String get kbdZoomIn => 'Zoom avant';

  @override
  String get kbdZoomOut => 'Zoom arrière';

  @override
  String get kbdZoomFit => 'Ajuster à la fenêtre';

  @override
  String get kbdPlayPause => 'Lecture ou pause';

  @override
  String get kbdCopyMedia => 'Copier';

  @override
  String get kbdSaveMedia => 'Enregistrer';

  @override
  String get kbdToggleMute => 'Couper ou activer le micro';

  @override
  String get kbdToggleCamera => 'Activer ou couper la caméra';

  @override
  String get kbdHangUp => 'Raccrocher';

  @override
  String get kbdGroupApp => 'App';

  @override
  String get kbdCloseWindow => 'Fermer la fenêtre';

  @override
  String get kbdMinimizeWindow => 'Réduire';

  @override
  String get kbdFullScreen => 'Plein écran';

  @override
  String get kbdHideApp => 'Masquer MonkeyHub';

  @override
  String get kbdQuit => 'Quitter MonkeyHub';

  @override
  String get kbdPanelTitle => 'Raccourcis clavier';

  @override
  String get kbdPanelSearchHint => 'Rechercher un raccourci';

  @override
  String get kbdPanelEmpty => 'Aucun raccourci trouvé';

  @override
  String kbdPeekHint(String key) {
    return 'Maintiens $key à tout moment pour voir les raccourcis de l’écran actuel';
  }

  @override
  String kbdPeekSetting(String key) {
    return 'Afficher les raccourcis en maintenant $key';
  }

  @override
  String get kbdPaletteHint => 'Ouvrir une discussion ou lancer une commande';

  @override
  String get kbdPaletteChats => 'Discussions';

  @override
  String get kbdPaletteCommands => 'Commandes';

  @override
  String get kbdPaletteEmpty => 'Aucun résultat';

  @override
  String get kbdPaletteMove => 'Naviguer';

  @override
  String get kbdPaletteOpen => 'Ouvrir';

  @override
  String get kbdPaletteClose => 'Fermer';

  @override
  String get msgDeskReactLabel => 'Réagir';

  @override
  String get msgDeskMoreLabel => 'Plus';

  @override
  String get msgDeskInfoLabel => 'Infos';

  @override
  String get kbdSeekBackward => 'Reculer de 5 secondes';

  @override
  String get kbdSeekForward => 'Avancer de 5 secondes';

  @override
  String get kbdMuteVideo => 'Couper ou activer le son de la vidéo';

  @override
  String get viewerSavedToDownloads => 'Enregistré dans Téléchargements';

  @override
  String get viewerDownloaded => 'Téléchargé';

  @override
  String get viewerShowInFinder => 'Afficher dans le Finder';

  @override
  String get viewerShowInFolder => 'Afficher dans le dossier';

  @override
  String get viewerCopied => 'Copié';

  @override
  String get viewerCopyFailed => 'Impossible de copier';

  @override
  String get hoverCompactLayoutTitle => 'Disposition compacte';

  @override
  String get hoverCompactLayoutSubtitle =>
      'Lignes plus basses et boutons plus petits, adaptés à une souris et un grand écran.';

  @override
  String get layoutPagerPrevious => 'Précédent';

  @override
  String get layoutPagerNext => 'Suivant';

  @override
  String get resultSheetMistakes => 'Erreurs';

  @override
  String get resultSheetHints => 'Indices';

  @override
  String get resultSheetStreak => 'Série';

  @override
  String resultSheetStreakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '1 jour',
    );
    return '$_temp0';
  }

  @override
  String get resultSheetNone => 'Aucun';

  @override
  String resultSheetToday(String game) {
    return '$game · Aujourd’hui';
  }

  @override
  String resultSheetYouFaster(String time) {
    return 'Vous avez été plus rapide de $time';
  }

  @override
  String resultSheetTheyFaster(String name, String time) {
    return '$name a été plus rapide de $time';
  }

  @override
  String get resultSheetSameTime => 'Même temps que vous';

  @override
  String get resultSheetFooter =>
      'Seul le temps compte pour le classement. Les erreurs et les indices sont là pour les curieux.';

  @override
  String get resultSheetHintNoRecord =>
      'Résolu avec des indices, donc pas de record absolu possible.';

  @override
  String get gameTierEasy => 'Facile';

  @override
  String get gameTierMedium => 'Moyen';

  @override
  String get gameTierHard => 'Difficile';

  @override
  String get gameComingSoon => 'Bientôt';

  @override
  String get gameComingSoonName => 'Nouveau casse-tête';

  @override
  String get chatGameNameTicTacToe => 'Morpion';

  @override
  String get chatGameNameConnectFour => 'Puissance 4';

  @override
  String get chatGameNameCheckers => 'Dames';

  @override
  String get chatGameNameReversi => 'Reversi';

  @override
  String get chatGameNameDots => 'Pipopipette';

  @override
  String get chatGameDescTicTacToe => 'Trois alignés pour gagner.';

  @override
  String get chatGameDescConnectFour =>
      'Lâche des jetons. Quatre alignés, c’est gagné.';

  @override
  String get chatGameDescCheckers => 'Saute pour prendre. Prends tout.';

  @override
  String get chatGameDescReversi =>
      'Encadre pour retourner. Le plus de pions gagne.';

  @override
  String get chatGameDescDots => 'Trace, ferme des boîtes, rejoue.';

  @override
  String get chatGameKindLive => 'Partie en direct';

  @override
  String get chatGameKindTurns => 'Tour par tour';

  @override
  String get chatGameStatusWaiting => 'En attente';

  @override
  String get chatGameStatusPlaying => 'En cours';

  @override
  String get chatGameStatusPaused => 'En pause';

  @override
  String get chatGameStatusFinished => 'Terminée';

  @override
  String get chatGameStatusEnded => 'Arrêtée';

  @override
  String get chatGameYourMove => 'À toi';

  @override
  String chatGameTurnOf(String name) {
    return 'Au tour de $name';
  }

  @override
  String chatGameWaitingFor(String name) {
    return 'En attente de $name';
  }

  @override
  String chatGameWonBy(String name) {
    return '$name a gagné';
  }

  @override
  String get chatGameYouWon => 'Tu as gagné';

  @override
  String get chatGameDraw => 'Égalité';

  @override
  String get chatGameNobodyWon => 'Tout le monde est parti, pas de gagnant';

  @override
  String chatGameReasonTimeout(String name) {
    return '$name n’a plus de temps';
  }

  @override
  String chatGameReasonResign(String name) {
    return '$name a abandonné';
  }

  @override
  String chatGameReasonLeft(String name) {
    return '$name est parti';
  }

  @override
  String get chatGameOpenSeat => 'Place libre';

  @override
  String get chatGameReady => 'Prêt';

  @override
  String get chatGameNotReady => 'Pas prêt';

  @override
  String chatGameWatchingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count spectateurs',
      one: '1 spectateur',
    );
    return '$_temp0';
  }

  @override
  String get chatGameJoin => 'Rejoindre';

  @override
  String get chatGameWatch => 'Regarder';

  @override
  String get chatGamePlay => 'Jouer';

  @override
  String get chatGameOpen => 'Ouvrir';

  @override
  String get chatGameRematch => 'Revanche';

  @override
  String get chatGameNotRanked =>
      'Juste pour le plaisir. Les jeux du chat ne comptent pas pour tes séries ni tes records.';

  @override
  String get chatGameNotRankedShort => 'Hors classement';

  @override
  String get chatGameImReady => 'Je suis prêt';

  @override
  String get chatGameUnready => 'Pas encore prêt';

  @override
  String get chatGameTakeSeat => 'Touche pour rejoindre';

  @override
  String get chatGameLeaveSeat => 'Quitter la place';

  @override
  String get chatGameStartsWhenReady => 'Commence quand tout le monde est prêt';

  @override
  String chatGameNeedPlayers(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Encore $count joueurs attendus',
      one: 'Encore 1 joueur attendu',
    );
    return '$_temp0';
  }

  @override
  String get chatGameWatchingLabel => 'Spectateurs';

  @override
  String get chatGameAskSwap => 'Demander à échanger';

  @override
  String chatGameSwapRequest(String name) {
    return '$name veut prendre ta place';
  }

  @override
  String get chatGameSwap => 'Échanger';

  @override
  String get chatGameDecline => 'Refuser';

  @override
  String get chatGameAccept => 'Accepter';

  @override
  String chatGameSwapAsked(String name) {
    return 'Demandé à $name';
  }

  @override
  String get chatGameLivePlay => 'Jouer en direct';

  @override
  String chatGameLiveOnline(String name) {
    return '$name est en ligne';
  }

  @override
  String chatGameLiveAsking(String name) {
    return 'Tu proposes à $name de jouer en direct';
  }

  @override
  String get chatGameLiveAskingSub => 'En attente de sa réponse';

  @override
  String chatGameLiveWants(String name) {
    return '$name veut jouer en direct';
  }

  @override
  String get chatGameLiveWantsSub =>
      'Passez en partie live, coup après coup, tout de suite';

  @override
  String get chatGameLiveNow => 'En direct';

  @override
  String get chatGameLiveUnavailable => 'Cette personne n\'est pas en ligne';

  @override
  String get chatGameLiveBusy =>
      'Une partie en direct est déjà en cours dans cette discussion';

  @override
  String get chatGameLiveExpired => 'La demande a expiré';

  @override
  String get chatGameCancel => 'Annuler';

  @override
  String get chatGameResign => 'Abandonner';

  @override
  String get chatGameResignConfirm => 'Abandonner cette partie ?';

  @override
  String get chatGameResignBody => 'Cela compte comme une défaite.';

  @override
  String get chatGameOfferDraw => 'Proposer l’égalité';

  @override
  String get chatGameDrawOffered => 'Égalité proposée';

  @override
  String chatGameDrawOfferFrom(String name) {
    return '$name propose l’égalité';
  }

  @override
  String chatGamePausedTitle(String name) {
    return '$name a quitté la partie';
  }

  @override
  String get chatGamePausedMany => 'Des joueurs sont partis';

  @override
  String get chatGamePausedBody => 'On garde le plateau un moment.';

  @override
  String get chatGamePausedYou =>
      'La partie reprend quand tout le monde revient.';

  @override
  String get chatGameLeave => 'Quitter la partie';

  @override
  String get chatGameGo => 'C’est parti !';

  @override
  String get chatGameNudge => 'Relancer';

  @override
  String get chatGameNudged => 'Relancé';

  @override
  String chatGameHoursLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count heures restantes',
      one: '1 heure restante',
    );
    return '$_temp0';
  }

  @override
  String chatGameMinutesLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes restantes',
      one: '1 minute restante',
    );
    return '$_temp0';
  }

  @override
  String get chatGameMoveFailed => 'Ce coup n’est pas passé';

  @override
  String get chatGameStale => 'Le plateau a changé. Réessaie.';

  @override
  String get chatGameStartTitle => 'Jouer une partie';

  @override
  String get chatGameMenuItem => 'Jeu';

  @override
  String get chatGameModeLive => 'En direct';

  @override
  String get chatGameBotEasyHint => 'Fait des erreurs. Idéal pour apprendre.';

  @override
  String get chatGameBotMediumHint =>
      'Joue correctement et bloque tes victoires.';

  @override
  String get chatGameBotHardHint => 'Anticipe plusieurs coups.';

  @override
  String get chatGameStart => 'Commencer';

  @override
  String get chatGameErrAlreadyLive =>
      'Une partie en direct est déjà en cours ici. Termine-la ou quitte-la d’abord.';

  @override
  String get chatGameErrTooMany =>
      'Tu as déjà 3 parties tour à tour ici. Termines-en une d’abord.';

  @override
  String get chatGameErrEphemeral =>
      'Impossible de jouer dans un chat où les messages disparaissent.';

  @override
  String get chatGameErrGeneric => 'Un problème est survenu. Réessaie.';

  @override
  String get chatGamePlayersTwo => '2 joueurs';

  @override
  String get chatGamePlayersUpToFour => '2–4 joueurs';

  @override
  String get chatGameBotName => 'Singe';

  @override
  String get chatGameBotBadge => 'Bot';

  @override
  String get chatGameNewGame => 'Nouvelle partie';

  @override
  String chatGameBannerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parties',
      one: '1 partie',
    );
    return '$_temp0';
  }

  @override
  String chatGameBannerYourMoves(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'À toi dans $count parties',
      one: 'À toi dans 1 partie',
    );
    return '$_temp0';
  }

  @override
  String get chatGameSheetTitle => 'Parties dans ce chat';

  @override
  String get chatGameGone => 'Cette partie n’est plus disponible.';

  @override
  String get chatGameSeatsLabel => 'Joueurs';

  @override
  String get gameFlowName => 'Flux';

  @override
  String get gameFutoshikiName => 'Futoshiki';

  @override
  String get gameNonogramName => 'Nonogramme';

  @override
  String get gameMinesweeperName => 'Démineur';

  @override
  String get gameStarbattleName => 'Bataille d’étoiles';

  @override
  String get gamePatchesName => 'Patchs';

  @override
  String get gameFlowRule => 'relie les points identiques, remplis chaque case';

  @override
  String get gameFutoshikiRule =>
      'de 1 à 5 une fois par ligne et colonne, chaque signe respecté';

  @override
  String get gameNonogramRule =>
      'noircis les cases pour respecter chaque indice';

  @override
  String get gameMinesweeperRule =>
      'ouvre chaque case sûre, sans jamais deviner';

  @override
  String get gameStarbattleRule =>
      'deux étoiles par ligne, colonne et couleur, jamais adjacentes';

  @override
  String get gamePatchesRule =>
      'découpe la grille en rectangles, un indice dans chacun';

  @override
  String get gameFlag => 'Drapeau';

  @override
  String get gameAutoDot => 'Points auto';

  @override
  String boardCellName(int row, int col) {
    return 'Ligne $row, colonne $col';
  }

  @override
  String get boardEmpty => 'vide';

  @override
  String get boardBlack => 'noir';

  @override
  String get boardWhite => 'blanc';

  @override
  String get boardLegalMove => 'coup possible';

  @override
  String get boardMoveHere => 'jouer ici';

  @override
  String boardColumnFilled(int column, int count, int total) {
    return 'Colonne $column, $count sur $total remplies';
  }

  @override
  String boardSquareName(int number) {
    return 'Case $number';
  }

  @override
  String get boardDarkMan => 'pion foncé';

  @override
  String get boardDarkKing => 'dame foncée';

  @override
  String get boardLightMan => 'pion clair';

  @override
  String get boardLightKing => 'dame claire';

  @override
  String boardBoxName(String cell) {
    return 'Case, $cell';
  }

  @override
  String get boardOpen => 'libre';

  @override
  String get boardDrawn => 'tracée';

  @override
  String boardClaimedBy(String name) {
    return 'prise par $name';
  }

  @override
  String boardHorizontalEdge(int row, int col) {
    return 'Ligne horizontale, rang $row, colonne $col';
  }

  @override
  String boardVerticalEdge(int row, int col) {
    return 'Ligne verticale, rang $row, colonne $col';
  }

  @override
  String get challengeAction => 'Défier';

  @override
  String get challengeTitle => 'Bats mon temps';

  @override
  String get challengeKind => 'Défi du jour';

  @override
  String challengeYouBeat(String time) {
    return 'Battu de $time';
  }

  @override
  String challengeStillStanding(String time) {
    return 'Toujours imbattu, de $time';
  }

  @override
  String get challengeTie => 'Égalité parfaite';

  @override
  String get challengeClosed => 'Cette grille est fermée';

  @override
  String get challengeYourTime => 'Ton temps à battre';

  @override
  String get challengeSent => 'Défi envoyé';

  @override
  String challengeTarget(String name, String time) {
    return '$name $time';
  }

  @override
  String challengeBeatName(String name, String time) {
    return 'Tu as battu le $time de $name';
  }

  @override
  String challengeKept(String name, String time) {
    return '$name le garde, de $time';
  }

  @override
  String challengeBackName(String name) {
    return 'Renvoie le défi à $name';
  }

  @override
  String challengeBackRoom(String room) {
    return 'Répondre dans $room';
  }

  @override
  String challengeFriendsPlayed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count amis ont joué',
      one: '1 ami a joué',
      zero: 'Aucun de tes amis ici n’a encore joué',
    );
    return '$_temp0';
  }

  @override
  String challengeYouAndFriendsPlayed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Toi et $count amis avez joué',
      one: 'Toi et 1 ami avez joué',
      zero: 'Pour l’instant, il n’y a que toi qui as joué',
    );
    return '$_temp0';
  }

  @override
  String get challengeFriendsOnlyNote =>
      'Seuls tes amis apparaissent ici. D’autres personnes de ce chat ont peut-être joué aussi.';

  @override
  String get chatGameNameLiarsDice => 'Dés menteurs';

  @override
  String get chatGameNameImposter => 'Imposteur';

  @override
  String get chatGameNameRace => 'Course de puzzles';

  @override
  String get chatGameDescLiarsDice =>
      'Mise sur des dés cachés. Démasque le menteur.';

  @override
  String get chatGameDescImposter =>
      'L’un de vous ne connaît pas le mot. Trouve qui.';

  @override
  String get chatGameDescRace =>
      'Le même puzzle pour tous. Le plus rapide gagne.';

  @override
  String chatGamePlayersRange(int min, int max) {
    return '$min à $max joueurs';
  }

  @override
  String chatGameNeedsPeople(int count) {
    return '$count personnes minimum';
  }

  @override
  String get chatGameVoiceOption => 'Indices à voix haute';

  @override
  String get chatGameVoiceOptionHint =>
      'Parlez en appel au lieu d’écrire les indices';

  @override
  String get chatGamePuzzleOption => 'Puzzle';

  @override
  String get chatGamePuzzleRandom => 'Au hasard';

  @override
  String chatGameStartNamed(String game) {
    return 'Lancer $game';
  }

  @override
  String chatGameLdRoundDice(int count, int round) {
    return 'Manche $round · $count dés';
  }

  @override
  String get chatGameLdYourDice => 'Tes dés';

  @override
  String get chatGameLdNoBid => 'Pas encore d’enchère';

  @override
  String chatGameLdBidBy(String name) {
    return 'Enchère de $name';
  }

  @override
  String get chatGameLdYourBid => 'Ton enchère';

  @override
  String get chatGameLdBid => 'Enchérir';

  @override
  String get chatGameLdLiar => 'Menteur !';

  @override
  String get chatGameLdOnesWild => 'Les 1 sont des jokers';

  @override
  String get chatGameLdOnesOnly => 'Enchère sur les 1 : pas de joker';

  @override
  String get chatGameLdHolds => 'L’enchère tient';

  @override
  String get chatGameLdBusted => 'Démasqué !';

  @override
  String chatGameLdThereWere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Il y en avait $count',
      one: 'Il y en avait 1',
    );
    return '$_temp0';
  }

  @override
  String chatGameLdLosesDie(String name) {
    return '$name perd un dé';
  }

  @override
  String get chatGameLdYouLoseDie => 'Tu perds un dé';

  @override
  String chatGameLdCalled(String name) {
    return '$name a crié au menteur';
  }

  @override
  String chatGameLdTimedOut(String name) {
    return 'Temps écoulé pour $name';
  }

  @override
  String get chatGameLdOut => 'Éliminé';

  @override
  String get chatGameLdQuantity => 'Combien';

  @override
  String get chatGameLdFace => 'Quelle face';

  @override
  String get chatGameLdFewer => 'Moins';

  @override
  String get chatGameLdMore => 'Plus';

  @override
  String get chatGameLdPrompt => 'Surenchéris ou crie au menteur';

  @override
  String get chatGameLdOpenPrompt => 'Ouvre les enchères';

  @override
  String get chatGameImpHoldToSee => 'Maintiens pour voir ta carte';

  @override
  String get chatGameImpYourWord => 'Ton mot';

  @override
  String get chatGameImpYouAre => 'Tu es l’imposteur';

  @override
  String chatGameImpCategory(String category) {
    return 'Catégorie : $category';
  }

  @override
  String get chatGameImpBlendIn =>
      'Fonds-toi dans le groupe. Personne d’autre ne le sait.';

  @override
  String get chatGameImpKeepSecret =>
      'Ne le dis pas directement. Donne des indices que les autres comprendront.';

  @override
  String get chatGameImpGotIt => 'Compris';

  @override
  String chatGameImpLooked(int count, int total) {
    return '$count sur $total ont regardé';
  }

  @override
  String chatGameImpGiving(String name) {
    return '$name donne un indice';
  }

  @override
  String get chatGameImpYourClue => 'À toi de donner un indice';

  @override
  String get chatGameImpClueHint => 'Un à quatre mots';

  @override
  String get chatGameImpClueField => 'Ton indice';

  @override
  String get chatGameImpSend => 'Envoyer';

  @override
  String get chatGameImpTooManyWords => 'Quatre mots maximum';

  @override
  String get chatGameImpPassed => 'A passé';

  @override
  String get chatGameImpSpoke => 'A parlé en appel';

  @override
  String get chatGameImpJoinCall => 'Rejoindre l’appel';

  @override
  String get chatGameImpOnCall => 'Tu es en appel';

  @override
  String get chatGameImpVoiceHint =>
      'Dis ton indice à voix haute, puis touche OK.';

  @override
  String get chatGameImpDone => 'OK';

  @override
  String get chatGameImpVoteTitle => 'Qui est l’imposteur ?';

  @override
  String get chatGameImpVoteHint =>
      'Touche un joueur pour voter. Tu peux changer jusqu’à la fin du temps.';

  @override
  String get chatGameImpSkip => 'Passer';

  @override
  String chatGameImpVoted(int count, int total) {
    return '$count sur $total ont voté';
  }

  @override
  String get chatGameImpVotedBadge => 'A voté';

  @override
  String get chatGameImpYourVote => 'Ton vote';

  @override
  String get chatGameImpGuessing => 'L’imposteur devine…';

  @override
  String get chatGameImpGuessHint =>
      'Tu es démasqué. Trouve le mot pour voler la victoire.';

  @override
  String get chatGameImpGuessField => 'Le mot est…';

  @override
  String get chatGameImpGuess => 'Deviner';

  @override
  String chatGameImpWas(String name) {
    return '$name était l’imposteur';
  }

  @override
  String get chatGameImpYouWere => 'Tu étais l’imposteur';

  @override
  String get chatGameImpTheWord => 'Le mot était';

  @override
  String chatGameImpTheyGuessed(String guess) {
    return 'A proposé « $guess »';
  }

  @override
  String chatGameImpVotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count votes',
      one: '1 vote',
    );
    return '$_temp0';
  }

  @override
  String chatGameImpSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ont passé',
      one: '1 a passé',
    );
    return '$_temp0';
  }

  @override
  String get chatGameImpReasonEscaped =>
      'Personne n’a été éliminé : l’imposteur s’en sort.';

  @override
  String get chatGameImpReasonWrong =>
      'L’équipe a éliminé la mauvaise personne.';

  @override
  String get chatGameImpReasonGuessed =>
      'Démasqué, mais l’imposteur a trouvé le mot.';

  @override
  String get chatGameImpReasonCaught => 'L’équipe a démasqué l’imposteur.';

  @override
  String get chatGameImpReasonImposterLeft => 'L’imposteur a quitté la partie.';

  @override
  String get chatGameImpReasonCrewLeft => 'Le reste de l’équipe est parti.';

  @override
  String get chatGameImpCrewWon => 'L’équipe a gagné';

  @override
  String get chatGameImpYourTeamWon => 'Ton équipe a gagné';

  @override
  String chatGameImpImposterWon(String name) {
    return '$name a gagné en imposteur';
  }

  @override
  String get chatGameImpYouWonImposter => 'Tu as gagné en imposteur';

  @override
  String get chatGameImpCardReveal => 'Chacun regarde sa carte';

  @override
  String chatGameImpCardClues(int count, int total) {
    return 'Indices · $count sur $total';
  }

  @override
  String get chatGameImpCardVote => 'Vote en cours';

  @override
  String chatGameRaceFinishedCount(int count, int total) {
    return '$count sur $total ont fini';
  }

  @override
  String chatGameRaceYouPlaced(int rank) {
    return 'Tu finis n° $rank';
  }

  @override
  String get chatGameRaceWaiting => 'En attente des autres';

  @override
  String get chatGameRaceTimeUp => 'Temps écoulé. Personne n’a fini.';

  @override
  String get chatGameRaceDnf => 'Pas fini';

  @override
  String get chatGameRaceLeft => 'Parti';

  @override
  String get chatGameRaceResults => 'Résultats';

  @override
  String get chatGameRaceSolved => 'Résolu !';

  @override
  String get chatGamePartyLeaveConfirm => 'Quitter la partie ?';

  @override
  String get chatGamePartyLeaveBody => 'Les autres continuent sans toi.';

  @override
  String get chatGameErrTooLate => 'Trop tard, le temps est écoulé';

  @override
  String get chatGameErrBadClue =>
      'Cet indice n’est pas valable. Un à quatre mots, sans lien.';

  @override
  String get chatGameErrBadGuess => 'Écris d’abord une réponse';

  @override
  String get chatGameErrNotSolved => 'La grille n’est pas encore résolue';

  @override
  String get chatGameNameChess => 'Échecs';

  @override
  String get chatGameDescChess => 'Fais échec et mat au roi.';

  @override
  String get chessPawn => 'pion';

  @override
  String get chessKnight => 'cavalier';

  @override
  String get chessBishop => 'fou';

  @override
  String get chessRook => 'tour';

  @override
  String get chessQueen => 'dame';

  @override
  String get chessKing => 'roi';

  @override
  String chessPieceWhite(String piece) {
    return '$piece, blancs';
  }

  @override
  String chessPieceBlack(String piece) {
    return '$piece, noirs';
  }

  @override
  String chessPromoteTo(String piece) {
    return 'Promouvoir en $piece';
  }

  @override
  String get kbdPeekDontShowAgain => 'Ne plus afficher';

  @override
  String get kbdPeekTurnedOff =>
      'C\'est noté, il ne s\'affichera plus. Tu peux le réactiver dans Réglages.';

  @override
  String get chatGameBadgeTurns => 'Tour à tour';

  @override
  String get chatGameSectionBoards => 'Jeux de plateau';

  @override
  String get chatGameSectionParty => 'Jeux de soirée';

  @override
  String get chatGameBoardsHintDm =>
      'En direct maintenant, ou tour à tour quand vous avez un moment.';

  @override
  String get chatGameBoardsHintGroup =>
      'En direct, ici même. Prends une place ou regarde.';

  @override
  String get chatGamePartyHint =>
      'Tout le monde joue en même temps, alors rameute la bande d’abord.';

  @override
  String get chatGameLiveTitle => 'Jouer en direct';

  @override
  String get chatGameLiveEveryone =>
      'Tout le monde joue en même temps, maintenant.';

  @override
  String get chatGameLivePause =>
      'Quelqu’un part ? Ça se met en pause. 2 minutes pour revenir, sinon il perd.';

  @override
  String get chatGameTurnsTitle => 'Jouer tour à tour';

  @override
  String get chatGameTurnsAnytime =>
      'Joue quand tu veux. Chaque coup arrive dans le chat.';

  @override
  String get chatGameTurnsClock =>
      '2 jours par coup. On lui envoie un rappel, et tu peux le relancer.';

  @override
  String get chatGameHowWillYouPlay => 'Tu veux jouer comment ?';

  @override
  String get botHubTitle => 'Jouer contre le bot';

  @override
  String botHubSubtitle(String bot) {
    return 'Juste toi et $bot. Apprends les coups, puis va battre tes amis.';
  }

  @override
  String get botHubLevelTitle => 'Quel niveau ?';

  @override
  String get botHubPickGame => 'Choisis un jeu';

  @override
  String get botHubCaption => 'Entraînement';

  @override
  String botHubGameCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jeux',
      one: '1 jeu',
    );
    return '$_temp0';
  }

  @override
  String get practiceNotRanked =>
      'Juste pour le plaisir. Ces parties ne comptent pas pour tes séries ni tes records.';

  @override
  String get chatGameMvYouPlayed => 'Tu as joué';

  @override
  String chatGameMvTheyPlayed(String name) {
    return '$name a joué';
  }

  @override
  String chatGameMvNumber(int count) {
    return 'Coup $count';
  }

  @override
  String chatGameMvColumn(int count) {
    return 'Colonne $count';
  }

  @override
  String get chatGameMvEarlier => 'Coup précédent';

  @override
  String get chatGameMvSend => 'Envoyer le coup';

  @override
  String get chatGameMvUndo => 'Annuler';

  @override
  String get chatGameMvStagedHint =>
      'Pas encore envoyé. Change d’avis ou appuie sur Envoyer.';

  @override
  String get chatGameMvSentToast => 'Coup envoyé. À l’autre de jouer.';

  @override
  String get chatGameMvYourTurnSub =>
      'Joue ton coup, puis envoie-le. Rien ne presse.';

  @override
  String get chatGameMvWaitingSub => 'On te prévient quand c’est ton tour.';

  @override
  String get chatGameMvNudgeLater =>
      'Tu pourras relancer après 12 h sans réponse';

  @override
  String get chatGameMvForfeitNote =>
      'Si le temps est écoulé, celui qui doit jouer perd';

  @override
  String get chatGameMvAgain => 'C’est encore à toi. Rejoue !';

  @override
  String get chatGameMvSending => 'Envoi…';

  @override
  String get howToNext => 'Suivant';

  @override
  String get howToWatchAgain => 'Revoir';

  @override
  String get howToGotIt => 'Compris';

  @override
  String get howToProTip => 'Astuce';

  @override
  String howToStepSemantic(int step, int total) {
    return 'Étape $step sur $total';
  }

  @override
  String get howToQueens1 =>
      'Une couronne par ligne, par colonne et par couleur.';

  @override
  String get howToQueens2 =>
      'Les couronnes ne se touchent pas. Même pas en diagonale.';

  @override
  String get howToQueens3 =>
      'Un tap pour un ×, deux pour une couronne, encore un pour effacer.';

  @override
  String get howToQueens4 =>
      'Avec l’option Croix auto, chaque case qu’une couronne exclut reçoit un × pour toi. Ensuite, regarde ce qui reste.';

  @override
  String get howToTango1 =>
      'Un tap pour un soleil, deux pour une lune. Remplis toutes les cases.';

  @override
  String get howToTango2 =>
      'Chaque ligne et chaque colonne, c’est moitié soleils, moitié lunes.';

  @override
  String get howToTango3 =>
      'Jamais 3 pareils à la suite, en ligne ou en colonne. 2, ça passe.';

  @override
  String get howToTango4 => '= veut dire pareil. × veut dire l’inverse.';

  @override
  String get howToTangoTip =>
      'Deux pareils côte à côte ? Les cases aux deux bouts prennent l’autre.';

  @override
  String get howToZip1 => 'Pars du 1 et glisse sur les numéros dans l’ordre.';

  @override
  String get howToZip2 =>
      'Passe par toutes les cases et termine sur le dernier numéro.';

  @override
  String get howToZip3 => 'Mauvais virage ? Reviens en arrière en glissant.';

  @override
  String get howToZipTip =>
      'Ne laisse aucune case isolée. Ramasse les coins et les bords au passage.';

  @override
  String get howToSudoku1 =>
      'Chaque ligne, colonne et bloc contient les chiffres de 1 à 6. Aucun doublon.';

  @override
  String get howToSudoku2 => 'Touche une case, puis un chiffre.';

  @override
  String get howToSudoku3 =>
      'Deux fois le même chiffre sur une ligne, une colonne ou un bloc ? Ça passe au rouge.';

  @override
  String get howToSudoku4 =>
      'Repère les lignes où il ne manque qu’un chiffre. C’est cadeau.';

  @override
  String get howToFlow1 =>
      'Glisse d’un point jusqu’à son jumeau pour tracer un tuyau.';

  @override
  String get howToFlow2 =>
      'Les tuyaux ne se croisent pas et toutes les cases doivent être remplies. Fais le détour.';

  @override
  String get howToFlowTip =>
      'Fais d’abord passer les tuyaux le long des bords. Le milieu suit tout seul.';

  @override
  String get howToFutoshiki1 =>
      'Remplis chaque case avec un chiffre de 1 à 5. Chaque ligne et chaque colonne contient chaque chiffre exactement une fois.';

  @override
  String get howToFutoshiki2 =>
      'La pointe du signe montre le plus petit chiffre.';

  @override
  String get howToFutoshiki3 => 'Un signe pas respecté passe au rouge.';

  @override
  String get howToFutoshikiTip =>
      'Suis les chaînes : si a < b < c, alors c vaut au moins 3.';

  @override
  String get howToNonogram1 =>
      'Chaque nombre est un bloc de cases coloriées sans trou. 5, c’est 5 cases à la suite.';

  @override
  String get howToNonogram2 =>
      '1 1, c’est deux cases seules avec au moins une case vide entre elles. L’écart peut aussi être plus grand.';

  @override
  String get howToNonogramOrder =>
      'L’ordre compte : les lignes se lisent de gauche à droite, les colonnes de haut en bas. 1 3, c’est d’abord un 1, puis un 3.';

  @override
  String get howToNonogram3 =>
      'Un tap pour colorier, un autre pour ×, encore un pour effacer. Glisse pour en faire plein d’un coup.';

  @override
  String get howToNonogram4 =>
      'Respecte tous les indices et le dessin caché apparaît.';

  @override
  String get howToNonogramTip =>
      'Commence par les gros indices. Un 7 dans une ligne de 10 couvre toujours les 4 du milieu.';

  @override
  String get howToMines1 =>
      'Ouvre toutes les cases sans mine. Les zones vides s’ouvrent toutes seules.';

  @override
  String get howToMines2 =>
      'Un nombre dit combien de mines le touchent, coins compris.';

  @override
  String get howToMines3 =>
      'Sûr que c’est une mine ? Appui long pour planter un drapeau.';

  @override
  String get howToMines4 =>
      'Une mine, c’est 30 secondes de pénalité. Mais tu n’as jamais besoin de deviner.';

  @override
  String get howToMinesTip =>
      'Un 1 avec une seule case cachée à côté ? C’est elle, la mine.';

  @override
  String get howToStars1 =>
      'Deux étoiles par ligne, par colonne et par couleur.';

  @override
  String get howToStars2 =>
      'Les étoiles ne se touchent pas. Même pas en diagonale.';

  @override
  String get howToStarsControls =>
      'Un tap pour un point, deux pour une étoile, encore un pour effacer.';

  @override
  String get howToStars3 =>
      'Avec l’option Points auto, une étoile met des points sur les cases autour d’elle. Quand une ligne a ses 2, le reste reçoit aussi des points.';

  @override
  String get howToPatches1 =>
      'Découpe la grille en rectangles. Chacun contient exactement un indice.';

  @override
  String get howToPatches2 =>
      'Le badge donne la forme du patch : carré, haut ou large. Un badge en pointillés veut dire qu’il peut prendre n’importe laquelle des trois. Le nombre, quand il y en a un, indique combien de cases le patch couvre.';

  @override
  String get howToPatches3 =>
      'Glisse d’un coin à l’autre pour découper un patch. Touche un patch pour l’enlever.';

  @override
  String get howToPatches4 =>
      'Un gros indice collé au bord ne rentre souvent que d’une façon. Commence par là.';

  @override
  String get howToCode1 =>
      'Un code secret de 4 symboles différents, sans doublon, t’attend. Casse-le.';

  @override
  String get howToCode2 => 'Vert : bon symbole, bonne place.';

  @override
  String get howToCode3 =>
      'Jaune : il est dans le code, mais ailleurs. Gris : il n’y est pas du tout.';

  @override
  String get howToCode4 => 'Tu as 6 essais. Moins tu en utilises, mieux c’est.';

  @override
  String get howToCodeTip =>
      'Utilise tes premiers essais sur des symboles nouveaux. Apprendre vaut mieux que deviner.';

  @override
  String get howToTtt1 =>
      'Chacun son tour, pose ton symbole. Aligne-en 3 et c’est gagné.';

  @override
  String get howToTtt2 =>
      'L’autre en a 2 alignés ? Pique la troisième case avant lui.';

  @override
  String get howToC41 =>
      'Touche une colonne pour lâcher un jeton. Il tombe le plus bas possible.';

  @override
  String get howToC42 =>
      'Aligne-en 4 pour gagner : à l’horizontale, à la verticale ou en diagonale.';

  @override
  String get howToC4Tip =>
      'Joue la colonne du milieu. Elle fait partie de plus de lignes de 4 que les autres.';

  @override
  String get howToCheckers1 =>
      'Les pions avancent d’une case en diagonale. Touche un pion, puis sa destination.';

  @override
  String get howToCheckers2 =>
      'Saute par-dessus un pion adverse pour le prendre. Si tu peux sauter, tu dois le faire. Le pion qui doit sauter est entouré.';

  @override
  String get howToCheckers3 =>
      'Tu atterris là où tu peux ressauter ? Continue. Un seul coup peut en prendre plusieurs.';

  @override
  String get howToCheckers4 =>
      'Atteins le bout du plateau et ton pion devient une dame. Les dames peuvent aussi reculer, mais toujours d’une seule case.';

  @override
  String get howToCheckersWin =>
      'Tu gagnes en prenant tous ses pions ou en le bloquant complètement. 40 coups chacun sans prise ni déplacement de pion, c’est l’égalité.';

  @override
  String get howToCheckersTip =>
      'Garde ta rangée du fond en place. Ça les empêche de faire des dames.';

  @override
  String get howToReversi1 =>
      'Pose un pion de façon à coincer une ligne des siens entre deux des tiens. Chaque coup doit en coincer au moins un.';

  @override
  String get howToReversi2 =>
      'Tous les pions coincés passent à ta couleur, dans toutes les directions d’un coup.';

  @override
  String get howToReversi3 =>
      'Aucun coup possible ? Ton tour saute. Quand plus personne ne peut jouer, celui qui a le plus de pions gagne.';

  @override
  String get howToReversiTip =>
      'Prends les coins. Un pion dans un coin ne peut jamais être retourné.';

  @override
  String get howToDots1 => 'Chacun son tour, trace un trait entre deux points.';

  @override
  String get howToDots2 => 'Ferme une boîte et elle est à toi. Et tu rejoues !';

  @override
  String get howToDots3 =>
      'Attention au troisième côté d’une boîte. Tu l’offres au joueur suivant.';

  @override
  String get howToDotsWin =>
      'Au dernier trait, celui qui a le plus de boîtes gagne.';

  @override
  String get howToChess1 =>
      'Touche une pièce pour voir où elle peut aller, puis touche une case.';

  @override
  String get howToChess2 =>
      'Va sur la case d’une pièce adverse pour la prendre.';

  @override
  String get howToChess3 =>
      'Amène un pion sur la dernière rangée et il devient une dame, ou ce que tu choisis.';

  @override
  String get howToChess4 =>
      'Échec, c’est ton roi attaqué : tu dois le sortir de là. Aucune issue ? Échec et mat, c’est fini. Aucun coup possible sans être en échec ? C’est l’égalité.';

  @override
  String get howToChessTip =>
      'Avant chaque coup, regarde ce qu’il peut te prendre.';

  @override
  String get howToLiars1 =>
      'Tout le monde lance 5 dés en secret. Tu ne vois que les tiens.';

  @override
  String get howToLiars2 =>
      'À ton tour, annonce qu’il y a au moins tant de dés d’une même face sur la table, en comptant ceux de tout le monde. Genre « quatre 3 ».';

  @override
  String get howToLiars3 =>
      'Les 1 sont des jokers : ils comptent comme n’importe quelle face. Sauf si l’enchère porte sur les 1.';

  @override
  String get howToLiars4 =>
      'Le joueur suivant doit surenchérir : plus de dés, ou autant d’une face plus haute…';

  @override
  String get howToLiars5 =>
      '…ou crier « menteur ! ». Tout le monde montre ses dés et on compte.';

  @override
  String get howToLiars6 =>
      'Au moins autant ? Celui qui a crié menteur perd un dé. Moins ? C’est l’auteur de l’enchère qui en perd un.';

  @override
  String get howToLiars7 =>
      'Plus de dés, tu es éliminé. Le dernier à en avoir gagne.';

  @override
  String get howToLiarsClock =>
      '45 secondes par tour. Passé ce délai, le jeu joue à ta place.';

  @override
  String get howToLiarsTip =>
      'Compte d’abord tes dés. Comme les 1 sont jokers, environ un tiers des dés des autres correspondent à la face que tu annonces.';

  @override
  String get howToImposter1 =>
      'Tout le monde reçoit le même mot secret. Sauf l’imposteur, qui n’a que la catégorie.';

  @override
  String get howToImposter2 =>
      'Chacun son tour, donne un indice court. Montre que tu connais le mot sans le griller.';

  @override
  String get howToImposterVoice =>
      'En mode vocal : dis ton indice à voix haute dans l’appel, puis touche OK.';

  @override
  String get howToImposter3 =>
      'Ensuite, tout le monde vote pour celui qu’il pense être l’imposteur, ou passe.';

  @override
  String get howToImposter4 =>
      'Démasqué ? L’imposteur a une dernière chance : s’il devine le mot, il vole la victoire. Mauvaise personne, égalité ou trop de joueurs qui passent ? L’imposteur gagne.';

  @override
  String get howToRace1 =>
      'Tout le monde reçoit le même puzzle tout neuf au même moment.';

  @override
  String get howToRace2 =>
      'Résous-le sur ton téléphone. Ta barre montre à tout le monde où tu en es.';

  @override
  String get howToRace3 => 'Le premier qui finit gagne. Tu as 10 minutes.';

  @override
  String get howToLive1 =>
      'Tout le monde joue en même temps. Dès que tous ont touché Je suis prêt, c’est parti.';

  @override
  String get howToLive2 =>
      'Quelqu’un quitte la partie ? Elle se met en pause pour tous. Il a 2 minutes pour revenir, sinon il perd.';

  @override
  String get howToLive3 =>
      'Les autres du chat peuvent regarder. Ils peuvent demander une place, et un joueur peut leur céder la sienne.';

  @override
  String get howToTurns1 =>
      'Joue ton coup, puis touche Envoyer le coup. Il arrive dans le chat comme un message.';

  @override
  String get howToTurns2 =>
      'Chaque coup a 2 jours. On lui envoie un rappel au bout de 20 heures, et après 12 heures de silence tu peux le relancer toi-même.';

  @override
  String get howToTurns3 =>
      'Pas de coup en 2 jours ? C’est perdu. Jusqu’à 3 parties en même temps par chat.';

  @override
  String momentActivityGamesSolvedAll(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jeux',
      one: '1 jeu',
    );
    return '$name a résolu $_temp0';
  }

  @override
  String momentActivityGamesSolvedSome(int count, String name, int solved) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count',
    );
    return '$name a résolu $solved jeux sur $_temp0';
  }

  @override
  String momentActivityGamesPlayed(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jeux',
      one: '1 jeu',
    );
    return '$name a joué à $_temp0';
  }

  @override
  String momentActivityHighlightsPosted(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count moments',
      one: '1 moment',
    );
    return '$name a publié $_temp0';
  }

  @override
  String podiumSharedBy(int count, String names, int place) {
    return 'Place $place, partagée par $count : $names';
  }

  @override
  String get myBestsLabel => 'Mes records';

  @override
  String recordsSharedBy(int count, String name) {
    return '$name +$count';
  }

  @override
  String get reportSheetDisclosureMessage =>
      'Signaler envoie ce message et les derniers messages de cette discussion aux modérateurs de MonkeyHub pour examen. La personne ne saura pas que vous l’avez signalée.';

  @override
  String get reportSheetDisclosureUser =>
      'Signaler envoie vos derniers messages avec cette personne aux modérateurs de MonkeyHub pour examen. Elle ne saura pas que vous l’avez signalée.';

  @override
  String get reportSheetDisclosureRoom =>
      'Signaler envoie les derniers messages de ce groupe aux modérateurs de MonkeyHub pour examen. Personne ici ne saura que vous l’avez signalé.';

  @override
  String get reportSheetAlsoBlock => 'Bloquer aussi cette personne';

  @override
  String get reportSentReviewed =>
      'Merci. Nos modérateurs examinent les signalements sous 24 heures.';

  @override
  String get reportSentAndBlocked =>
      'Merci. Nos modérateurs examinent les signalements sous 24 heures. Vous avez bloqué cette personne.';

  @override
  String get reportTooMany =>
      'Vous avez envoyé beaucoup de signalements. Réessayez un peu plus tard.';

  @override
  String get reportFailed => 'Impossible d’envoyer le signalement. Réessayez.';

  @override
  String get riReportPerson => 'Signaler cette personne';

  @override
  String get riReportGroup => 'Signaler ce groupe';

  @override
  String get moderationActionRemoveMessage => 'Supprimer le message';

  @override
  String get moderationActionBan => 'Bannir l’utilisateur';

  @override
  String get moderationActionUnban => 'Lever le bannissement';

  @override
  String get moderationActionDismiss => 'Classer le signalement';

  @override
  String get moderationConfirmRemoveTitle => 'Supprimer ce message ?';

  @override
  String get moderationConfirmRemoveBody =>
      'Il est supprimé pour tout le monde dans la conversation. La fiche du signalement en garde une copie.';

  @override
  String get moderationActionRemoveContent =>
      'Supprimer le moment ou le commentaire';

  @override
  String get moderationConfirmRemoveContentTitle =>
      'Supprimer ce moment ou ce commentaire ?';

  @override
  String get moderationConfirmRemoveContentBody =>
      'Il est supprimé pour tout le monde, avec ses réponses et ses médias. La carte du signalement garde sa copie.';

  @override
  String get moderationConfirmBanTitle => 'Bannir ce compte ?';

  @override
  String get moderationConfirmBanBody =>
      'Il est déconnecté partout, ne peut plus se reconnecter, disparaît de la recherche et quitte tous les salons publics. Vous pouvez lever le bannissement depuis cette fiche.';

  @override
  String get moderationActionDone => 'Terminé';

  @override
  String get moderationActionFailed => 'Cela n’a pas abouti. Réessayez.';

  @override
  String get moderationCantBan =>
      'Les modérateurs et les comptes système ne peuvent pas être bannis.';

  @override
  String get messageFilterBlocked =>
      'Ce message ne peut pas être envoyé car il pourrait contenir des propos inappropriés.';

  @override
  String get nameInappropriate =>
      'Ce nom pourrait contenir des propos inappropriés. Choisissez-en un autre.';

  @override
  String get authErrorAccountSuspended =>
      'Votre compte a été suspendu pour non-respect des Conditions d’utilisation.';

  @override
  String get authErrorLastGuardian =>
      'Tu es le seul tuteur d’un compte enfant. Ajoute d’abord un autre tuteur ou supprime le compte enfant.';

  @override
  String get authSuspendedDeleteAction => 'Supprimer mon compte';

  @override
  String get authSuspendedDeleteFailed =>
      'Nous n’avons pas pu supprimer ton compte. Vérifie ta connexion et réessaie. Si ça échoue encore, contacte l’assistance.';

  @override
  String get authSuspendedDeleteRetry => 'Réessayer';

  @override
  String get authSuspendedDeleteDone =>
      'Ton compte est en cours de suppression et tu es déconnecté·e. Cela peut prendre quelques minutes.';

  @override
  String get authSuspendedDeleteNeedPassword =>
      'Reconnecte-toi avec ton mot de passe, Apple ou Google pour supprimer ce compte.';

  @override
  String authSuspendedDeleteConfirmTitle(String username) {
    return 'Supprimer @$username ?';
  }

  @override
  String get authSuspendedDeleteSignInAgain =>
      'Cette connexion avec Apple ou Google a expiré. Touche de nouveau le bouton Apple ou Google, puis supprime ton compte.';

  @override
  String get authSuspendedDeleteNotAllowed =>
      'Ce compte n’est pas suspendu, il ne peut donc pas être supprimé d’ici.';

  @override
  String get termsConsentPrefix => 'J’accepte les ';

  @override
  String get termsConsentLink => 'Conditions d’utilisation (CLUF)';

  @override
  String get termsConsentSuffix =>
      ' et je comprends qu’aucune tolérance n’est accordée aux contenus répréhensibles ni aux utilisateurs abusifs.';

  @override
  String get termsConsentSemanticLabel =>
      'Accepter les Conditions d’utilisation';

  @override
  String get termsMustAccept =>
      'Veuillez accepter les Conditions d’utilisation pour continuer.';

  @override
  String get termsSheetTitle => 'Conditions d’utilisation';

  @override
  String get termsSheetBody =>
      'Pour continuer à utiliser MonkeyHub, veuillez accepter nos Conditions d’utilisation. Les contenus répréhensibles et les comportements abusifs n’ont pas leur place ici, et nos modérateurs examinent les contenus signalés.';

  @override
  String get termsSheetAccept => 'Accepter et continuer';

  @override
  String get termsAcceptFailed => 'Enregistrement impossible. Réessayez.';

  @override
  String get settingsHubContactSupport => 'Contacter l’assistance';

  @override
  String get reportSheetDisclosureMoment =>
      'Signaler envoie ce moment aux modérateurs de MonkeyHub pour examen. La personne ne saura pas que vous l\'avez signalée.';

  @override
  String get reportSheetDisclosureComment =>
      'Signaler envoie ce commentaire aux modérateurs de MonkeyHub pour examen. La personne ne saura pas que vous l\'avez signalée.';

  @override
  String get sendLimitRateLimited =>
      'Vous envoyez trop vite. Patientez un instant puis réessayez.';

  @override
  String get sendLimitStorageFull =>
      'Votre stockage est plein. Supprimez des photos ou fichiers envoyés pour libérer de l\'espace.';

  @override
  String get sendLimitFileTooLarge =>
      'Ce fichier est trop volumineux pour être envoyé.';

  @override
  String get sendLimitMessageTooLong =>
      'Ce message est trop long. Essayez de le diviser en plusieurs messages.';

  @override
  String get limitTooOften =>
      'Vous faites cela trop souvent. Réessayez dans un petit moment.';

  @override
  String get limitSocialLinkRequired =>
      'Liez votre compte Apple ou Google pour faire cela. Vous le trouverez dans Profil, sous Comptes liés.';

  @override
  String get limitRoomFull => 'Ce salon est complet.';

  @override
  String get limitRemovedFromRoom =>
      'Vous avez été retiré de ce salon. Un administrateur peut vous réinviter.';

  @override
  String get limitTooManyRooms =>
      'Vous êtes dans trop de salons. Quittez d\'abord un salon que vous n\'utilisez plus.';

  @override
  String get limitRoomTextTooLong =>
      'Ce nom ou cette description est trop long. Les noms doivent faire moins de 100 caractères et les descriptions moins de 500.';

  @override
  String get limitNotYourFile =>
      'Ce fichier ne peut pas être utilisé. Sélectionnez-le à nouveau et réessayez.';

  @override
  String get limitDeviceLoginBusy =>
      'Les codes de connexion sont saturés pour le moment. Réessayez dans une minute.';

  @override
  String get limitRequestMessages =>
      'Vous ne pouvez plus rien envoyer tant que votre demande n\'est pas acceptée.';

  @override
  String get mediaSendViewOnceTip => 'Ne pourra l\'ouvrir qu\'une fois';

  @override
  String get mediaSendSpoilerTip =>
      'Cachée sous la poussière jusqu\'au toucher';

  @override
  String get mediaSendSpoilerNote => 'Cachée jusqu\'au toucher';

  @override
  String get mediaSendSpoilerOnSemanticLabel => 'Spoiler : activé';

  @override
  String get mediaSendSpoilerOffSemanticLabel => 'Spoiler : désactivé';

  @override
  String get mediaSpoilerRevealSemanticLabel =>
      'Spoiler. Touchez pour afficher';

  @override
  String get voiceTranscriptShow => 'Afficher la transcription';

  @override
  String get voiceTranscriptHide => 'Masquer la transcription';

  @override
  String voiceTranscriptCellularPrompt(String size) {
    return 'Bartleby fait les transcriptions sur ton téléphone. Il lui faut d\'abord un téléchargement unique de $size.';
  }

  @override
  String voiceTranscriptDownloadAction(String size) {
    return 'Télécharger $size';
  }

  @override
  String voiceTranscriptDownloading(String received, String total) {
    return 'Bartleby se prépare · $received sur $total';
  }

  @override
  String get voiceTranscriptOneTimeNote =>
      'Une seule fois. Ensuite, les transcriptions fonctionnent hors ligne.';

  @override
  String get voiceTranscriptCancel => 'Annuler';

  @override
  String get voiceTranscriptWorking => 'Transcription…';

  @override
  String get voiceTranscriptFailedNetwork =>
      'Impossible de télécharger le modèle vocal.';

  @override
  String voiceTranscriptFailedStorage(String size) {
    return 'Espace insuffisant. Le modèle vocal a besoin de $size.';
  }

  @override
  String get voiceTranscriptFailedAudio =>
      'Impossible de lire ce message vocal.';

  @override
  String get voiceTranscriptFailed =>
      'Impossible de transcrire ce message vocal.';

  @override
  String get voiceTranscriptRetry => 'Réessayer';

  @override
  String get voiceTranscriptNoSpeech => 'Aucune parole dans ce message vocal.';

  @override
  String get voiceTranscriptFetching => 'Récupération de la vidéo…';

  @override
  String get voiceTranscriptFailedAudioVideo =>
      'Impossible de lire cette vidéo.';

  @override
  String get voiceTranscriptFailedVideo =>
      'Impossible de transcrire cette vidéo.';

  @override
  String get voiceTranscriptNoSpeechVideo => 'Aucune parole dans cette vidéo.';

  @override
  String get voiceTranscriptTooLarge =>
      'Cette vidéo est trop volumineuse pour être transcrite sur cet appareil.';

  @override
  String get voiceTranscriptOnDevice => 'Transcrit sur cet appareil';

  @override
  String voiceTranscriptLanguageOnDevice(String language) {
    return '$language · sur cet appareil';
  }

  @override
  String get voiceTranscriptCopy => 'Copier';

  @override
  String get voiceTranscriptCopied => 'Transcription copiée';

  @override
  String get storageKindSpeechModel => 'Transcriptions vocales';

  @override
  String get voiceTranscriptBuiltInCredit => 'Reconnaissance vocale d\'Apple';

  @override
  String voiceTranscriptBuiltInLanguageCredit(String language) {
    return '$language · reconnaissance vocale d\'Apple';
  }

  @override
  String get voiceTranscriptUpgradeLink => 'De meilleures transcriptions';

  @override
  String voiceTranscriptUpgradeOffer(String size) {
    return 'Mauvaise langue ou mauvais mots ? Avec un téléchargement unique de $size, Bartleby reconnaît la langue parlée et en connaît près de 100. Ensuite, il fonctionne hors ligne.';
  }

  @override
  String get voiceTranscriptNotNow => 'Pas maintenant';

  @override
  String get appOnlyGetApp => 'Obtenir l\'appli';

  @override
  String get appOnlyScanHint =>
      'Scanne avec ton téléphone pour obtenir l\'appli';

  @override
  String get appOnlyBlockedInApp =>
      'Captures et enregistrements d\'écran sont bloqués dans l\'appli';

  @override
  String get appOnlyViewOnceTitle => 'S\'ouvre dans l\'appli';

  @override
  String appOnlyViewOnceBody(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'web':
          'Ton navigateur ne peut pas bloquer les captures d\'écran, donc les messages à vue unique ne s\'ouvrent pas ici. Ouvre-le dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
      'other':
          'Linux ne peut pas bloquer les captures d\'écran, donc les messages à vue unique ne s\'ouvrent pas ici. Ouvre-le dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
    });
    return '$_temp0';
  }

  @override
  String get appOnlyViewOnceSealed =>
      'Il reste scellé jusqu\'à ce que tu l\'ouvres';

  @override
  String get appOnlySecretTitle =>
      'Les salons secrets s\'ouvrent dans l\'appli';

  @override
  String appOnlySecretBody(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'web':
          'Ton navigateur ne peut pas bloquer les captures d\'écran, donc les salons secrets restent fermés ici et rien ne s\'y charge. Ouvre celui-ci dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
      'other':
          'Linux ne peut pas bloquer les captures d\'écran, donc les salons secrets restent fermés ici et rien ne s\'y charge. Ouvre celui-ci dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
    });
    return '$_temp0';
  }

  @override
  String get appOnlySecretTimers =>
      'Les messages d\'ici disparaissent quand même à l\'heure prévue';

  @override
  String get appOnlySecretPreview => 'Ouvre l\'appli pour lire';

  @override
  String get appOnlyTranscriptTitle => 'Transcriptions';

  @override
  String get appOnlyTranscriptBody =>
      'MonkeyHub transforme les messages vocaux en texte sur ton propre appareil, pas sur un serveur. Un navigateur ne peut pas le faire, donc les transcriptions sont dans l\'appli sur ton téléphone ou ton ordinateur.';

  @override
  String get appOnlyTranscriptOnDevice => 'Faites directement sur ton appareil';

  @override
  String get appOnlyTranscriptNoUpload =>
      'Aucun audio n\'est envoyé nulle part pour être transcrit';

  @override
  String get appOnlyTranscriptOffline =>
      'Fonctionne hors ligne une fois installé';

  @override
  String get liveCallChipVoice => 'Appel vocal';

  @override
  String get liveCallChipVideo => 'Appel vidéo';

  @override
  String get companionBartlebyTagline => 'Met les messages vocaux par écrit';

  @override
  String get companionBartlebyBlurb =>
      'Bartleby écoute les messages vocaux et les met par écrit, ici même, sur ton téléphone. Ni le son ni les mots n\'en sortent jamais.';

  @override
  String get bartlebyQuote =>
      '« Je préférerais ne pas envoyer ta voix où que ce soit. »';

  @override
  String get bartlebyStatusEveryLanguage => 'Prêt pour près de 100 langues';

  @override
  String get bartlebyStatusBuiltInOnly => 'Langues intégrées uniquement';

  @override
  String get bartlebyBuiltInHeader => 'Langues prêtes sans téléchargement';

  @override
  String get bartlebyBuiltInFooter =>
      'Ton appareil les a déjà pour Siri et la dictée, alors Bartleby les utilise en premier, sans rien télécharger. Les autres langues ont besoin du téléchargement ci-dessous.';

  @override
  String get bartlebyBuiltInFooterModel =>
      'Le téléchargement ci-dessous couvre aussi celles-ci, alors Bartleby l\'utilise pour tous les messages vocaux.';

  @override
  String get bartlebyBuiltInNone => 'Aucune sur cet appareil pour l\'instant';

  @override
  String get bartlebyModelTitle => 'De meilleures transcriptions';

  @override
  String get bartlebyModelDetail =>
      'Reconnaît la langue parlée. Près de 100 langues, fonctionne hors ligne';

  @override
  String bartlebyModelInstalled(String size) {
    return 'Sur cet appareil · $size';
  }

  @override
  String bartlebyStorageUsed(String size) {
    return 'Bartleby occupe $size sur cet appareil, transcriptions enregistrées comprises.';
  }

  @override
  String get bartlebyStorageEmpty =>
      'Bartleby n\'occupe aucun espace sur cet appareil.';

  @override
  String get bartlebyCellularTitle => 'Télécharger en données mobiles ?';

  @override
  String bartlebyCellularBody(String size) {
    return 'C\'est un téléchargement unique de $size. Attends le Wi-Fi si tu préfères ne pas utiliser ton forfait.';
  }

  @override
  String get bartlebyRemoveKeepsTranscripts =>
      'Les transcriptions que tu as déjà sont conservées.';

  @override
  String get settingsSearchKwTranscripts =>
      'transcription, message vocal, parole, dictée';

  @override
  String get chatGameTakeback => 'Reprendre';

  @override
  String chatGameTakebackFrom(String name) {
    return '$name demande à reprendre son dernier coup';
  }

  @override
  String get chatGameTakebackAsked => 'Demande de reprise envoyée';

  @override
  String chatGameTakebacksLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Encore $count reprises',
      one: 'Encore 1 reprise',
      zero: 'Plus de reprise possible',
    );
    return '$_temp0';
  }

  @override
  String get chatGameNoTakebacksHard =>
      'Pas de reprise contre le bot difficile';

  @override
  String get chatGameYouResigned => 'Tu as abandonné';

  @override
  String get chatGameDrawAgreed => 'Match nul accepté';

  @override
  String chatGameBotPlaysOn(String name) {
    return '$name veut continuer';
  }

  @override
  String get chatGameDrawTooSoon =>
      'Tu pourras reproposer la nulle dans deux coups';

  @override
  String get chatGameTakebackTooSoon =>
      'La reprise de ce coup a déjà été refusée';

  @override
  String get chatGameMoves => 'Coups';

  @override
  String get chatGameBackToGame => 'Revenir au coup actuel';

  @override
  String get chatGameNoMovesYet => 'Aucun coup pour l\'instant';

  @override
  String get chatGameKeysReplay => '← et → pour revoir les coups';

  @override
  String get partyLdAcesRule =>
      'Pour passer aux 1, la moitié suffit, arrondie au-dessus. Pour quitter les 1, il faut le double plus un.';

  @override
  String get partyRaceGrace =>
      'Dès que quelqu’un finit, les autres ont encore 2 minutes.';

  @override
  String get partyImposterClueRule => 'Jamais le mot lui-même';

  @override
  String get partyLdKeys =>
      '↑ ↓ quantité · 1–6 face · Entrée enchérir · L menteur';

  @override
  String get partyImposterVoteKeys =>
      'Appuie sur le numéro d’une ligne pour voter · 0 pour passer';

  @override
  String get dailyStandingsHintedNote =>
      'Les grilles résolues avec un indice sont classées après celles sans indice';

  @override
  String get howToPatchesControls =>
      'Glisse d’un coin à l’autre pour découper un patch. Fais glisser un côté ou un coin d’un patch pour changer sa forme. Touche un patch pour l’enlever.';

  @override
  String dropConfirmTitle(String room) {
    return 'Envoyer à $room ?';
  }

  @override
  String dropConfirmMore(int count) {
    return 'et $count de plus';
  }

  @override
  String get dropConfirmSend => 'Envoyer';

  @override
  String get streakCelebrateLabel => 'jours de série';

  @override
  String get streakCelebrateTier1 => 'Bien lancé';

  @override
  String get streakCelebrateTier2 => 'En feu';

  @override
  String get streakCelebrateTier3 => 'Inarrêtable';

  @override
  String get streakCelebrateTier4 => 'Légendaire';

  @override
  String get powerSavingHeader => 'Économie d\'énergie';

  @override
  String get powerSavingAuto => 'Automatique';

  @override
  String get powerSavingAutoOffSub =>
      'Apaise les animations quand ta batterie est faible ou que ton téléphone économise l\'énergie';

  @override
  String get powerSavingAutoOnSub =>
      'Actif : ton téléphone économise l\'énergie';

  @override
  String get powerSavingNever => 'Jamais';

  @override
  String get powerSavingNeverSub =>
      'Animations complètes, même en économie d\'énergie';

  @override
  String get powerSavingAlways => 'Toujours';

  @override
  String get powerSavingAlwaysSub =>
      'Animations calmes pour économiser la batterie, quoi que dise le téléphone';

  @override
  String get profileDeletedAccount => 'Compte supprimé';

  @override
  String get devicesHeroCaption =>
      'Utilise MonkeyHub sur ordinateur ou sur le web.';

  @override
  String get devicesLinkNew => 'Lier un nouvel appareil';

  @override
  String get devicesLinkedHeader => 'Appareils liés';

  @override
  String devicesLinkedOn(String date) {
    return 'Lié le $date';
  }

  @override
  String devicesLastActive(String when) {
    return 'Dernière activité : $when';
  }

  @override
  String get devicesMoreActions => 'Plus d’actions';

  @override
  String get devicesEmptyList => 'Aucun appareil lié';

  @override
  String get deviceLinkScanTitle => 'Scanner le code QR';

  @override
  String get deviceLinkScanInstruction =>
      'Scanne le code affiché sur l’appareil que tu veux lier.';

  @override
  String get deviceLinkEnterCodeInstead => 'Saisir le code';

  @override
  String get deviceLinkScanInstead => 'Scanner le code QR';

  @override
  String get deviceLinkEnterCodeTitle => 'Saisis le code';

  @override
  String get deviceLinkEnterCodeBody =>
      'Saisis le code à 6 chiffres affiché sur l’appareil que tu veux lier.';

  @override
  String get deviceLinkFinishTitle => 'Terminer la liaison';

  @override
  String get deviceLinkLinkedHud => 'Lié';

  @override
  String get deviceLinkLinkedToast => 'Appareil lié';

  @override
  String get linuxTrayOpen => 'Ouvrir MonkeyHub';

  @override
  String get linuxTrayQuit => 'Quitter MonkeyHub';

  @override
  String get linuxCloseTitle => 'Garder MonkeyHub ouvert ?';

  @override
  String get linuxCloseBody =>
      'Continue de recevoir tes messages après avoir fermé la fenêtre. Ce bureau n\'a pas d\'icône dans la zone de notification, donc MonkeyHub restera réduit. Tu peux changer ça dans les Réglages.';

  @override
  String get linuxCloseKeep => 'Garder ouvert';

  @override
  String get linuxCloseQuit => 'Quitter';

  @override
  String get linuxKeepRunningTitle => 'Rester actif en arrière-plan';

  @override
  String get linuxKeepRunningSubtitleTray =>
      'Reste dans la zone de notification quand tu fermes la fenêtre, pour que messages et appels te parviennent toujours';

  @override
  String get linuxKeepRunningSubtitleNoTray =>
      'Reste réduit quand tu fermes la fenêtre, pour que messages et appels te parviennent toujours';

  @override
  String get lowPowerToast =>
      'L\'économie d\'énergie est activée, certaines animations sont donc en pause';

  @override
  String get lowBatteryToast =>
      'Batterie faible, certaines animations sont donc en pause';

  @override
  String get powerSavingAutoLowBatterySub =>
      'Activé en ce moment : ta batterie est faible';

  @override
  String get failedSendSheetTitle => 'Message non envoyé';

  @override
  String get failedSendSheetBody =>
      'Ce message n\'est pas parti. Réessaie de l\'envoyer ou supprime-le.';

  @override
  String get failedSendSheetRetry => 'Réessayer';

  @override
  String get longMessageSentAsFileToast =>
      'Trop long pour un seul message, il a donc été envoyé en fichier texte';

  @override
  String get videoQualityAutoLowerTitle => 'Baisser si la connexion est faible';

  @override
  String get videoQualityAutoLowerFootnote =>
      'Quand ta connexion ne suit pas en 1080p ou 4K, l\'appel passe à une qualité qu\'elle peut tenir et te prévient. Si c\'est désactivé, l\'appel te prévient et tu choisis.';

  @override
  String callQualityLoweredBanner(String quality) {
    return 'Connexion faible. Vidéo passée en $quality.';
  }

  @override
  String callQualityOfferBanner(String quality) {
    return 'Ta connexion ne suit pas en $quality.';
  }

  @override
  String callQualityOfferAction(String quality) {
    return 'Passer en $quality';
  }

  @override
  String get fightTitle => 'Jungle Fist';

  @override
  String get fightHubSubtitle =>
      'Combats en 1 contre 1 en temps réel. Entraîne-toi contre le bot.';

  @override
  String get fightLobbyIntro =>
      'Choisis un style et le niveau du bot, puis bats-toi. Le premier à gagner deux manches remporte le match.';

  @override
  String get fightLookTitle => 'Style';

  @override
  String get fightLookCartoon => 'Cartoon';

  @override
  String get fightLookPainted => 'Peint';

  @override
  String get fightLookPixel => 'Pixel art';

  @override
  String get fightLookFootnote =>
      'Change seulement l\'apparence des combats sur ton écran. Tu peux le modifier à tout moment, même en plein combat depuis le menu pause.';

  @override
  String get bananasTryInTraining => 'Essayer à l’entraînement';

  @override
  String bananasUnlockFor(int price) {
    return 'Débloquer · 🍌 $price';
  }

  @override
  String get bananasYours => 'À toi';

  @override
  String get bananasHostFootnote =>
      'Quand tu lances la partie, tout le monde y joue, même sans l’avoir.';

  @override
  String bananasHostChip(String host) {
    return 'Partie de $host';
  }

  @override
  String get bananasAskRematch => 'Demander une revanche';

  @override
  String get bananasRematchText => 'Revanche ? 🎮';

  @override
  String get bananasReasonFighter =>
      'Débloque ce combattant pour l’utiliser en combat en ligne.';

  @override
  String get bananasReasonStage =>
      'Débloque cette arène pour y organiser des combats.';

  @override
  String get bananasReasonLook =>
      'Le style te plaît ? Débloque-le pour le garder.';

  @override
  String get bananasReasonGame => 'Débloque ce jeu pour le lancer toi-même.';

  @override
  String get fightFighterTitle => 'Combattant';

  @override
  String get fightComingSoon => 'Bientôt';

  @override
  String get fightStart => 'Combattre';

  @override
  String get fightPaused => 'Pause';

  @override
  String get fightResume => 'Reprendre';

  @override
  String get fightRestart => 'Recommencer';

  @override
  String get fightQuit => 'Quitter';

  @override
  String get fightYouWin => 'Victoire';

  @override
  String get fightYouLose => 'Défaite';

  @override
  String get fightDrawResult => 'Égalité';

  @override
  String get fightRematch => 'Revanche';

  @override
  String get fightKeyboardHint =>
      'Déplace-toi avec WASD ou les flèches. J léger, K lourd, L spécial, Space roulade, I super. Échap met en pause.';

  @override
  String fightHudRound(int n) {
    return 'MANCHE $n';
  }

  @override
  String get fightHudFight => 'COMBAT !';

  @override
  String get fightHudKo => 'K.O.';

  @override
  String get fightHudTime => 'TEMPS';

  @override
  String fightHudWins(String name) {
    return '$name GAGNE';
  }

  @override
  String get fightHudDraw => 'ÉGALITÉ';

  @override
  String fightHudHits(int count) {
    return '$count COUPS';
  }

  @override
  String get fightSoundLabel => 'Son';

  @override
  String get fightMusicLabel => 'Musique';

  @override
  String get chatGameDescFight =>
      'Combat 1 contre 1 en temps réel. Au meilleur des trois rounds.';

  @override
  String get chatGameFightDisputed =>
      'Les téléphones n’étaient pas d’accord. Compte comme match nul.';

  @override
  String get howToFight1 =>
      'Fais glisser le stick à gauche pour bouger. Léger, Lourd, Spécial et Roulade sont à droite. Au clavier : WASD ou flèches, J, K, L et Espace.';

  @override
  String get howToFight2 =>
      'Super s’allume quand tu as 2 barres de jauge. Au clavier, appuie sur I.';

  @override
  String get howToFight3 =>
      'Maintiens vers l’arrière pour parer. Accroupis-toi pour parer les coups bas. Les coups sautés se parent debout.';

  @override
  String get howToFight4 =>
      'Léger et Lourd ensemble au corps à corps, c’est une projection. Elle passe la parade.';

  @override
  String get howToFight5 =>
      'Léger, Léger, Lourd s’enchaîne sur un spécial. Place la chaîne et annule-la pour un gros combo.';

  @override
  String get howToFight6 =>
      'Se battre remplit ta jauge. Un spécial EX coûte 1 barre et un Super en coûte 2.';

  @override
  String get howToFight7 =>
      'Au meilleur des 3 rounds, 60 secondes chacun. Gagne deux rounds pour remporter le match.';

  @override
  String get fightOnlineMenuTitle => 'Le combat continue';

  @override
  String get fightOnlineBackToFight => 'Retour au combat';

  @override
  String get fightOnlineForfeit => 'Abandonner';

  @override
  String get fightOnlineBackToChat => 'Retour au chat';

  @override
  String get fightOnlineWaitingOpponent => 'En attente d\'un adversaire';

  @override
  String get fightOnlineJoin => 'Rejoindre le combat';

  @override
  String get fightOnlineReady => 'Je suis prêt';

  @override
  String get fightOnlineReadyDone => 'Prêt';

  @override
  String fightOnlineWaitingReady(String name) {
    return 'En attente de $name';
  }

  @override
  String get fightOnlineReadyHint =>
      'Le combat commence dès que vous êtes prêts tous les deux.';

  @override
  String fightOnlineConnecting(String name) {
    return 'Connexion à $name…';
  }

  @override
  String fightOnlineCouldNotConnect(String name) {
    return 'Impossible de se connecter à $name. Vérifie ta connexion et réessaie.';
  }

  @override
  String get fightOnlineTryAgain => 'Réessayer';

  @override
  String get fightOnlineLost => 'Connexion perdue';

  @override
  String fightOnlinePing(int ms) {
    return 'Ping $ms ms';
  }

  @override
  String get fightOnlineResultDisputed =>
      'Vos téléphones n\'étaient pas d\'accord sur le résultat, c\'est donc une égalité.';

  @override
  String fightOnlineResultLeft(String name) {
    return '$name a quitté le combat.';
  }

  @override
  String get fightOnlineUpdateHint =>
      'Vous avez besoin tous les deux de la dernière version de MonkeyHub.';

  @override
  String get fightGamepadHint =>
      'Manette : stick ou croix directionnelle pour bouger. A léger, X lourd, B spécial, Y super, RB roulade, Start met en pause.';

  @override
  String get fightFamilyHuman => 'Humain';

  @override
  String get fightFamilyMonkey => 'Singe';

  @override
  String get fightFamilyAnimal => 'Animal';

  @override
  String get fightFamilyLegend => 'Légende';

  @override
  String get fightPickFighter => 'Choisis ton combattant';

  @override
  String get fightTapToChange => 'Touche pour changer';

  @override
  String get fightOpponentHidden => 'Révélé au début';

  @override
  String get fightTrainingTitle => 'Entraînement';

  @override
  String get fightTrainingReset => 'Réinitialiser';

  @override
  String get fightTrainingLoop => 'Boucle';

  @override
  String get fightTrainingHitboxes => 'Hitboxes';

  @override
  String get fightTrainingFrameData => 'Données d\'images';

  @override
  String get fightTrainingStartup => 'Démarrage';

  @override
  String get fightTrainingActive => 'Actif';

  @override
  String get fightTrainingRecovery => 'Récupération';

  @override
  String get fightTrainingDamage => 'Dégâts';

  @override
  String get fightTrainingHits => 'Coups';

  @override
  String get fightTrainingBlock => 'Blocage';

  @override
  String get fightTrainingHeightHigh => 'Haut';

  @override
  String get fightTrainingHeightMid => 'Moyen';

  @override
  String get fightTrainingHeightLow => 'Bas';

  @override
  String get fightTrainingHeightUnblockable => 'Imparable';

  @override
  String get fightTrainingNormals => 'Normaux';

  @override
  String get fightTrainingSpecials => 'Spéciaux';

  @override
  String get fightTrainingSuper => 'Super';

  @override
  String get fightTrainingCounters => 'Suites de contre';

  @override
  String get fightTrainingCounterHint =>
      'Prends la posture, puis encaisse un coup';

  @override
  String get fightTrainingFlagKnockdown => 'Mise au sol';

  @override
  String get fightTrainingFlagLaunch => 'Projection';

  @override
  String get fightTrainingFlagWallBounce => 'Rebond mural';

  @override
  String get fightTrainingFlagGroundBounce => 'Rebond au sol';

  @override
  String get fightTrainingFlagProjectile => 'Projectile';

  @override
  String get fightTrainingFlagGrab => 'Saisie';

  @override
  String get fightTrainingFlagArmor => 'Armure';

  @override
  String get fightTrainingFlagInvulnerable => 'Invulnérable';

  @override
  String get fightTrainingFlagInvStrike => 'Invulnérable aux coups';

  @override
  String get fightTrainingFlagInvThrow => 'Invulnérable aux saisies';

  @override
  String get fightTrainingFlagInvProjectile => 'Invulnérable aux projectiles';

  @override
  String get fightTrainingFlagCounter => 'Posture de contre';

  @override
  String get fightTrainingFlagTrap => 'Piège';

  @override
  String get fightTrainingPause => 'Pause';

  @override
  String get fightTrainingPlay => 'Reprendre';

  @override
  String get fightTrainingStep => 'Avancer d\'une image';

  @override
  String get fightTrainingChangeFighter => 'Changer de combattant';

  @override
  String get fightTrainingFreePlay => 'Jeu libre';

  @override
  String get fightTrainingMoves => 'Techniques';

  @override
  String get fightTrainingLegend =>
      'L Léger, H Lourd, S Spécial, → vers l\'adversaire';

  @override
  String get fightTrainingSandbag => 'Sac de frappe';

  @override
  String get fightTrainingDummyFighter => 'Combattant';

  @override
  String get fightTrainingDummy => 'Mannequin';

  @override
  String get fightTrainingKeyHint => '[ ] parcourt les coups, Entrée répète';

  @override
  String get fightTrainingMoveStandLight => 'Léger debout';

  @override
  String get fightTrainingMoveStandLight2 => 'Léger 2';

  @override
  String get fightTrainingMoveFinisher => 'Finisseur';

  @override
  String get fightTrainingMoveStandHeavy => 'Lourd debout';

  @override
  String get fightTrainingMoveCrouchLight => 'Léger accroupi';

  @override
  String get fightTrainingMoveSweep => 'Balayage';

  @override
  String get fightTrainingMoveJumpLight => 'Léger sauté';

  @override
  String get fightTrainingMoveJumpHeavy => 'Lourd sauté';

  @override
  String get fightTrainingMoveFwdHeavy => 'Lourd avant';

  @override
  String get fightTrainingMoveThrow => 'Projection';

  @override
  String get fightStageTitle => 'Décor';

  @override
  String get fightStageRandom => 'Aléatoire';

  @override
  String get fightStageHostPicks => 'L\'hôte choisit le décor';

  @override
  String get fightStageRooftop => 'Toit';

  @override
  String get fightStageTemple => 'Temple de mousse';

  @override
  String get fightStageNeon => 'Ruelle néon';

  @override
  String get fightStageAurora => 'Sanctuaire de l\'aurore';

  @override
  String get fightStageCanyon => 'Canyon à midi';

  @override
  String get fightStageDeck => 'Pont au clair de lune';

  @override
  String get newRoomPreviewUntitled => 'Salon sans nom';

  @override
  String get newRoomPreviewSecretBadge => 'SECRET';

  @override
  String get newRoomPictureSemantic =>
      'Photo du salon. Touche pour en choisir une';

  @override
  String get newRoomPictureRemoveSemantic => 'Retirer la photo du salon';

  @override
  String get newRoomSectionPeople => 'Personnes';

  @override
  String get newRoomPeopleOnlyYou => 'toi seul pour l\'instant';

  @override
  String newRoomPeopleYouPlus(int count) {
    return 'toi + $count';
  }

  @override
  String get newRoomPeopleSearchHint => 'Rechercher des amis';

  @override
  String get newRoomPeopleNoFriends =>
      'Les amis que tu ajoutes pourront être invités ici.';

  @override
  String get newRoomPeopleNoMatch => 'Aucun ami ne correspond';

  @override
  String get newRoomSectionRoom => 'Salon';

  @override
  String get newRoomKindRegular => 'Normal';

  @override
  String get newRoomKindSecret => 'Secret';

  @override
  String get newRoomKindRegularDesc => 'Les messages restent.';

  @override
  String get newRoomKindSecretDesc =>
      'Les messages disparaissent toujours et les captures d\'écran sont bloquées. Une fois secret, toujours secret.';

  @override
  String get newRoomSectionFind => 'Qui peut le trouver';

  @override
  String get newRoomFindInviteOnly => 'Sur invitation';

  @override
  String get newRoomFindFindable => 'Visible';

  @override
  String get newRoomPasswordSwitch => 'Verrouiller avec un mot de passe';

  @override
  String get newRoomAddDescription => '+ Ajouter une description';

  @override
  String get newRoomSubRegular => 'normal';

  @override
  String newRoomSubSecretSent(String time) {
    return 'secret · $time après l\'envoi';
  }

  @override
  String newRoomSubSecretSeen(String time) {
    return 'secret · $time après la vue';
  }

  @override
  String get newRoomSubLocked => 'verrouillé';

  @override
  String get newRoomSubJustYou => 'toi seul';

  @override
  String get privacyVanishShareReadsTitle =>
      'Partager mes lectures dans les chats éphémères';

  @override
  String get privacyVanishShareReadsFootnote =>
      'Un message éphémère disparaît 10 secondes après avoir été lu, donc l\'expéditeur peut savoir que tu l\'as lu.';

  @override
  String get privacyVanishShareReadsAnytime =>
      'Tu peux changer ça quand tu veux.';

  @override
  String get privacyDeviceHeader => 'Sur cet appareil';

  @override
  String get privacyHideInSwitcherTitle =>
      'Masquer le contenu dans le sélecteur d\'apps';

  @override
  String get privacyHideInSwitcherDesc =>
      'Floute MonkeyHub dans le sélecteur d\'apps pour que les chats n\'apparaissent pas dans l\'aperçu. Fonctionne sur iPhone et iPad, et sur Android 13 et versions ultérieures.';

  @override
  String get privacyIncognitoKeyboardTitle => 'Clavier incognito';

  @override
  String get privacyIncognitoKeyboardDesc =>
      'Demande à ton clavier de ne pas apprendre ni suggérer de mots quand tu écris dans les chats. Toujours activé dans les salons secrets.';

  @override
  String get messageLifeAfterSeen => 'Après la vue';

  @override
  String get messageLifeAfterSent => 'Après l\'envoi';

  @override
  String get messageLifeCaptionSeen =>
      'Disparaît au bout de 24 heures maximum, vu ou non.';

  @override
  String get messageLifeCaptionSent => 'Compte à partir de l\'envoi.';

  @override
  String get messageLifeRulerLabel => 'Minuteur des messages';

  @override
  String get forkHintSwipeUp => 'Glisse vers le haut';

  @override
  String get forkSubChoose => 'pour parler ou faire disparaître';

  @override
  String get forkSubTalk => 'pour parler';

  @override
  String get forkSubJoin => 'pour rejoindre';

  @override
  String get forkSubVanishOn => 'pour activer le mode éphémère';

  @override
  String get forkSubVanishOff => 'pour désactiver le mode éphémère';

  @override
  String get forkReleaseTalk => 'Relâche pour parler';

  @override
  String get forkReleaseJoin => 'Relâche pour rejoindre';

  @override
  String get forkReleaseVanishOn => 'Relâche pour l\'activer';

  @override
  String get forkReleaseVanishOff => 'Relâche pour le désactiver';

  @override
  String get forkDragDownCancel => 'glisse vers le bas pour annuler';

  @override
  String get forkChipVanish => 'Éphémère';

  @override
  String get forkChipTurnOff => 'Désactiver';

  @override
  String get forkChipTalk => 'Parler';

  @override
  String get forkChipJoin => 'Rejoindre';

  @override
  String get forkFailGeneric => 'Impossible. Réessaie.';

  @override
  String get forkFailCallFull => 'Cette discussion vocale est pleine.';

  @override
  String get forkActionStartHuddle => 'Lancer une discussion vocale';

  @override
  String get forkActionJoinHuddle => 'Rejoindre la discussion vocale';

  @override
  String get forkActionVanishOn => 'Activer le mode éphémère';

  @override
  String get forkActionVanishOff => 'Désactiver le mode éphémère';

  @override
  String get forkToastVanishAlreadyOn => 'Le mode éphémère est déjà activé';

  @override
  String get forkToastVanishAlreadyOff => 'Le mode éphémère est déjà désactivé';

  @override
  String newRoomInviteFailed(String names) {
    return 'Impossible d\'inviter $names. Tu peux les inviter depuis le salon.';
  }

  @override
  String get huddleBarNobodyElse => 'Personne d\'autre pour l\'instant';

  @override
  String huddleBarNamesTwo(String first, String second) {
    return '$first et $second';
  }

  @override
  String huddleBarNamesMore(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count autres',
      one: '1 autre',
    );
    return '$name et $_temp0';
  }

  @override
  String huddleBarSemantics(String names) {
    return 'Discussion vocale. $names';
  }

  @override
  String get huddleBarOpenSemantics => 'Ouvrir la discussion vocale';

  @override
  String get huddleChipSemantics => 'Discussion vocale en cours';

  @override
  String get huddleRingSomeone => 'Appeler quelqu\'un';

  @override
  String get huddleRingFailed => 'Impossible de les appeler. Réessaie.';

  @override
  String get huddleAloneLine => 'Tu voulais parler · Personne n\'est venu';

  @override
  String huddleHistoryLine(String duration, String people) {
    return 'Discussion vocale · $duration · $people';
  }

  @override
  String huddlePeopleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '$count personne',
    );
    return '$_temp0';
  }

  @override
  String get huddleDurationUnderMinute => 'moins d\'une minute';

  @override
  String huddleDurationMinutes(int count) {
    return '$count min';
  }

  @override
  String huddleDurationHours(int hours, String minutes) {
    return '$hours h $minutes min';
  }

  @override
  String get liveCallChipHuddle => 'Vocal';

  @override
  String get vanishHeaderStatus => 'éphémère activé';

  @override
  String get vanishComposerHint => 'Message éphémère · reste court';

  @override
  String get vanishLongHint =>
      'Les longs messages peuvent disparaître avant la fin';

  @override
  String get vanishClockLabel => '24 h';

  @override
  String vanishLeftHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours heures',
      one: '1 heure',
    );
    return 'Disparaît dans $_temp0';
  }

  @override
  String vanishLeftMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes',
      one: '1 minute',
    );
    return 'Disparaît dans $_temp0';
  }

  @override
  String get vanishRingSemantics => 'Disparaît bientôt';

  @override
  String get vanishSealedSemantics =>
      'Message éphémère. S\'ouvre dans l\'appli';

  @override
  String get vanishAfterSeen10 => '10 secondes';

  @override
  String get vanishAfterSeen60 => '1 minute';

  @override
  String get vanishAfterSeen3600 => '1 heure';

  @override
  String vanishAfterSeenOther(int count) {
    return '$count secondes';
  }

  @override
  String vanishSysOn(String name, String timer) {
    return '$name a activé le mode éphémère · $timer après la lecture';
  }

  @override
  String vanishSysOnSelf(String timer) {
    return 'Tu as activé le mode éphémère · $timer après la lecture';
  }

  @override
  String vanishSysChange(String name, String timer) {
    return '$name a réglé le mode éphémère sur $timer après la lecture';
  }

  @override
  String vanishSysChangeSelf(String timer) {
    return 'Tu as réglé le mode éphémère sur $timer après la lecture';
  }

  @override
  String vanishSysOff(String name) {
    return '$name a désactivé le mode éphémère';
  }

  @override
  String get vanishSysOffSelf => 'Tu as désactivé le mode éphémère';

  @override
  String get vanishSysChangeAction => 'Modifier';

  @override
  String get vanishExplainTitle => 'Mode éphémère';

  @override
  String vanishExplainSeen(String timer) {
    return 'Les messages disparaissent $timer après avoir été vus par tous.';
  }

  @override
  String get vanishExplain24h =>
      'Si quelqu\'un ne partage pas le Vu, les messages durent 24 heures.';

  @override
  String get vanishExplainShots => 'Les captures d\'écran sont bloquées.';

  @override
  String get vanishExplainApp =>
      'Le web et Linux ne peuvent pas bloquer les captures d\'écran, donc ces messages n\'y sont pas affichés.';

  @override
  String get vanishTimerPickerTitle => 'Disparaître après la vue';

  @override
  String vanishCardDm(String name, String timer) {
    return 'Tu ne partages pas ton Vu, donc les messages de $name pour toi durent 24 heures. Les tiens disparaissent toujours $timer après que $name les a vus. Partager tes lectures ici pour que les siens disparaissent aussi ?';
  }

  @override
  String vanishCardGroup(String timer) {
    return 'Tu ne partages pas ton Vu, donc les messages qu\'on t\'envoie ici durent 24 heures. Partager tes lectures ici pour qu\'ils disparaissent $timer après avoir été vus par tous ?';
  }

  @override
  String get vanishSettingsNote =>
      'Tu peux changer ça quand tu veux dans Réglages › Confidentialité.';

  @override
  String get vanishCardShare => 'Partager mes lectures ici';

  @override
  String get vanishCardKeep => 'Ne pas partager ici';

  @override
  String get vanishCardDismissSemantics => 'Ne pas partager ici';

  @override
  String vanishNoteShared(String timer) {
    return 'Tu partages tes lectures ici, donc les messages disparaissent $timer après avoir été vus par tous.';
  }

  @override
  String get vanishNoteKept =>
      'Tu ne partages pas tes lectures ici, donc les messages qu\'on t\'envoie durent 24 heures.';

  @override
  String get vanishedParent => 'Disparu';

  @override
  String appOnlyVanishBody(String platform) {
    String _temp0 = intl.Intl.selectLogic(platform, {
      'web':
          'Ton navigateur ne peut pas bloquer les captures d\'écran, donc les messages éphémères restent scellés ici et ne comptent jamais comme lus. Ouvre ce chat dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
      'other':
          'Linux ne peut pas bloquer les captures d\'écran, donc les messages éphémères restent scellés ici et ne comptent jamais comme lus. Ouvre ce chat dans MonkeyHub sur ton téléphone, ou sur un ordinateur Mac ou Windows.',
    });
    return '$_temp0';
  }

  @override
  String get appOnlyVanishUnread =>
      'Les messages scellés ne comptent jamais comme lus';

  @override
  String get holdMenuReleaseToCancel => 'Relâchez pour annuler';

  @override
  String get forkSlideToChoose => 'Glisse pour choisir';

  @override
  String get forkLetGoCancel => 'relâche ici pour annuler';

  @override
  String get forkSlideBackCancel => 'reviens au centre pour annuler';

  @override
  String get forkChipVanishSub => 'Les messages disparaissent';

  @override
  String get forkChipTurnOffSub => 'Les messages restent';

  @override
  String get forkChipTalkSub => 'Personne n\'est appelé';

  @override
  String forkChipJoinSub(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes ici',
      one: '1 personne ici',
    );
    return '$_temp0';
  }

  @override
  String get callBubbleCalling => 'Appel en cours…';

  @override
  String callBubbleIncomingCall(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo entrant',
      'other': 'Appel vocal entrant',
    });
    return '$_temp0';
  }

  @override
  String callBubbleOutgoingCall(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo sortant',
      'other': 'Appel vocal sortant',
    });
    return '$_temp0';
  }

  @override
  String callBubbleCall(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo',
      'other': 'Appel vocal',
    });
    return '$_temp0';
  }

  @override
  String callBubbleMissed(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo manqué',
      'other': 'Appel vocal manqué',
    });
    return '$_temp0';
  }

  @override
  String get callBubbleNoAnswer => 'Sans réponse';

  @override
  String callBubbleCancelled(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo annulé',
      'other': 'Appel vocal annulé',
    });
    return '$_temp0';
  }

  @override
  String callBubbleDeclined(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'video': 'Appel vidéo refusé',
      'other': 'Appel vocal refusé',
    });
    return '$_temp0';
  }

  @override
  String callBubbleOutgoingDuration(String duration) {
    return 'Sortant · $duration';
  }

  @override
  String callBubbleIncomingDuration(String duration) {
    return 'Entrant · $duration';
  }

  @override
  String get callBubbleOutgoing => 'Sortant';

  @override
  String get callBubbleIncoming => 'Entrant';

  @override
  String get callBubbleTapToCallBack => 'Touchez pour rappeler';

  @override
  String callBubbleAnsweredOn(String device) {
    return 'Répondu sur $device';
  }

  @override
  String get callBubbleQualityFair => 'Connexion moyenne';

  @override
  String get callBubbleQualityPoor => 'Mauvaise connexion';

  @override
  String get callBubbleJoin => 'Rejoindre';

  @override
  String callBubblePeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '$count personne',
    );
    return '$_temp0';
  }

  @override
  String callBubbleMissedRun(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels manqués',
      one: '$count appel manqué',
    );
    return '$_temp0';
  }

  @override
  String callBubbleRunBadge(int count) {
    return '×$count';
  }

  @override
  String get callBubbleShowLess => 'Afficher moins';

  @override
  String get callBubbleRinging => 'Ça sonne…';

  @override
  String callBubblePreviewDuration(String title, String duration) {
    return '$title · $duration';
  }

  @override
  String get callsTabNavLabel => 'Appels';

  @override
  String get callsTabNavShort => 'APPELS';

  @override
  String get callsTabSettingsToggle => 'Onglet Appels';

  @override
  String get callsTabSettingsToggleSub =>
      'Afficher ton historique d\'appels dans la barre d\'onglets';

  @override
  String get callsTabLiveNow => 'En direct';

  @override
  String get callsTabLiveHuddle => 'Huddle';

  @override
  String get callsTabLiveGroupCall => 'Appel de groupe';

  @override
  String callsTabPeople(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '1 personne',
    );
    return '$_temp0';
  }

  @override
  String callsTabLiveJoinSemantic(String name) {
    return 'Rejoindre l\'appel dans $name';
  }

  @override
  String get callsTabFavourites => 'Favoris';

  @override
  String callsTabFavouriteSemantic(String name) {
    return 'Appeler $name';
  }

  @override
  String callsTabTalkTimeThisWeek(String duration) {
    return 'Cette semaine : $duration en appel';
  }

  @override
  String get callsTabTalkTimeNone => 'Pas encore d\'appels cette semaine';

  @override
  String get callsTabTalkTimeSheetTitle => 'Cette semaine';

  @override
  String callsTabCallCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count appels',
      one: '1 appel',
    );
    return '$_temp0';
  }

  @override
  String callsTabTalkTimeFootnote(String start) {
    return 'Ne compte que le temps pendant lequel tu étais connecté en appel, du $start jusqu\'à maintenant. Les appels sonnés, manqués ou refusés ne comptent pas.';
  }

  @override
  String get callsTabTopPeople => 'Avec qui tu parles le plus';

  @override
  String callsTabDurationHM(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String callsTabDurationM(int minutes) {
    return '$minutes min';
  }

  @override
  String callsTabDurationS(int seconds) {
    return '$seconds s';
  }

  @override
  String get callsTabFilterAll => 'Tous';

  @override
  String get callsTabFilterMissed => 'Manqués';

  @override
  String get callsTabToday => 'Aujourd\'hui';

  @override
  String get callsTabYesterday => 'Hier';

  @override
  String get callsTabVoiceCall => 'Appel vocal';

  @override
  String get callsTabVideoCall => 'Appel vidéo';

  @override
  String get callsTabOpenChat => 'Ouvrir la discussion';

  @override
  String get callsStatsPeriodMonth => '30 jours';

  @override
  String get callsStatsPeriodAll => 'Tout';

  @override
  String get callsStatsAnswered => 'Répondus';

  @override
  String get callsStatsMissed => 'Manqués';

  @override
  String get callsStatsLongest => 'Appel le plus long';

  @override
  String get callsStatsAverage => 'Appel moyen';

  @override
  String get callsStatsVoice => 'Vocal';

  @override
  String get callsStatsVideo => 'Vidéo';

  @override
  String get callsStatsOutgoing => 'Sortants';

  @override
  String get callsStatsIncoming => 'Entrants';

  @override
  String get callsStatsBusiestHour => 'Heure la plus active';

  @override
  String get callsStatsBusiestDay => 'Jour le plus actif';

  @override
  String get callsStatsStreak => 'Série';

  @override
  String callsStatsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count jours',
      one: '1 jour',
    );
    return '$_temp0';
  }

  @override
  String callsStatsBestStreak(String days) {
    return 'Record : $days';
  }

  @override
  String callsStatsAllTimeNote(int count) {
    return 'D\'après vos $count derniers appels. Seul le temps de connexion est compté.';
  }

  @override
  String get callsTabDeleteFromHistory => 'Supprimer de l\'historique';

  @override
  String get callsTabInAudio => 'Appel vocal entrant';

  @override
  String get callsTabInVideo => 'Appel vidéo entrant';

  @override
  String get callsTabOutAudio => 'Appel vocal sortant';

  @override
  String get callsTabOutVideo => 'Appel vidéo sortant';

  @override
  String get callsTabMissedAudio => 'Appel vocal manqué';

  @override
  String get callsTabMissedVideo => 'Appel vidéo manqué';

  @override
  String get callsTabNoAnswer => 'Sans réponse';

  @override
  String get callsTabDeclined => 'Refusé';

  @override
  String get callsTabCancelled => 'Annulé';

  @override
  String get callsTabHuddle => 'Huddle';

  @override
  String get callsTabEmptyTitle => 'Pas encore d\'appels';

  @override
  String get callsTabEmptyMessage =>
      'Les appels vocaux et vidéo que tu passes ou reçois apparaîtront ici.';

  @override
  String get callsTabEmptyMissedTitle => 'Aucun appel manqué';

  @override
  String get callsTabEmptyMissedMessage => 'Tu es à jour.';

  @override
  String get callsTabNewCall => 'Nouvel appel';

  @override
  String get callsTabNewCallSearch => 'Rechercher des amis';

  @override
  String get callsTabNewCallEmpty => 'Ajoute des amis pour les appeler.';

  @override
  String get callsTabNewCallNoMatch => 'Personne ne correspond.';

  @override
  String get callsTabDetailsStarted => 'Démarré';

  @override
  String get callsTabDetailsRang => 'A sonné';

  @override
  String get callsTabDetailsAnswered => 'Décroché';

  @override
  String callsTabDetailsAnsweredOn(String platform) {
    return 'Décroché sur $platform';
  }

  @override
  String callsTabDetailsMovedTo(String platform) {
    return 'Transféré sur $platform';
  }

  @override
  String get callsTabDetailsTalkTime => 'Durée de l\'appel';

  @override
  String get callsTabDetailsRingTime => 'Temps de sonnerie';

  @override
  String get callsTabDetailsEnded => 'Terminé';

  @override
  String callsTabDetailsTalked(String duration) {
    return 'Durée : $duration';
  }

  @override
  String get callsTabDetailsMessage => 'Message';

  @override
  String get callsTabPlatformIos => 'iPhone';

  @override
  String get callsTabPlatformMacos => 'Mac';

  @override
  String get callsTabPlatformAndroid => 'Android';

  @override
  String get callsTabPlatformWindows => 'Windows';

  @override
  String get callsTabPlatformLinux => 'Linux';

  @override
  String get callsTabPlatformWeb => 'le web';

  @override
  String get callsTabQualityTitle => 'Connexion';

  @override
  String get callsTabQualityGood => 'Bonne connexion du début à la fin';

  @override
  String callsTabQualityFair(int percent) {
    return 'Saccadée pendant $percent % de l\'appel';
  }

  @override
  String callsTabQualityPoor(int percent) {
    return 'Mauvaise connexion pendant $percent % de l\'appel';
  }

  @override
  String get callsTabDeletedChat => 'Discussion supprimée';

  @override
  String get callsTabUnknown => 'Inconnu';

  @override
  String get callsTabLoadFailed => 'Impossible de charger tes appels.';

  @override
  String callsTabRowSemantic(String detail, String name, String time) {
    return '$name, $detail, $time';
  }

  @override
  String get destinationsGamesLabel => 'Jeux';

  @override
  String get destinationsGamesShort => 'JEUX';

  @override
  String get gamesTabTodayLabel => 'Jeux du jour';

  @override
  String chatRequestsFolderLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Demandes, $count en attente',
      one: 'Demandes, $count en attente',
    );
    return '$_temp0';
  }

  @override
  String get chatFindFriendsTitle => 'Trouve tes amis';

  @override
  String get chatFindFriendsBody =>
      'Ajoute les gens que tu connais pour discuter, partager ta journée et jouer ensemble.';

  @override
  String get callsTabFavAdd => 'Ajouter aux favoris';

  @override
  String get callsTabFavRemove => 'Retirer des favoris';

  @override
  String get callsTabFavNotNow => 'Pas maintenant';

  @override
  String get callsTabFavAddTitle => 'Ajouter un favori';

  @override
  String get callsTabFavAddLabel => 'Ajouter';

  @override
  String get callsTabFavEmpty =>
      'Épingle les personnes que tu appelles le plus. Touche + pour en ajouter une.';

  @override
  String get callsTabFavPickerEmpty => 'Personne d\'autre à ajouter.';

  @override
  String callsTabFavSuggestCalls(int count, String name) {
    return 'Tu as appelé $name $count fois ces 30 derniers jours';
  }

  @override
  String callsTabFavSuggestTime(String name, String time) {
    return 'Tu as parlé avec $name pendant $time ces 30 derniers jours';
  }

  @override
  String get callsTabFavAddFailed =>
      'Impossible d\'ajouter aux favoris. Réessaie.';

  @override
  String get callsTabFavRemoveFailed =>
      'Impossible de retirer des favoris. Réessaie.';

  @override
  String roomContentCountPhotos(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString photos',
      one: '$countString photo',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountVideos(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString vidéos',
      one: '$countString vidéo',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fichiers',
      one: '$countString fichier',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountVoice(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString messages vocaux',
      one: '$countString message vocal',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountLinks(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString liens',
      one: '$countString lien',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountSaved(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString messages enregistrés',
      one: '$countString message enregistré',
    );
    return '$_temp0';
  }

  @override
  String roomContentCountSplit(String photos, String videos) {
    return '$photos, $videos';
  }

  @override
  String get uiKitAutoTitle => 'Automatique';

  @override
  String uiKitAutoBody(String style) {
    return 'Choisit le meilleur style pour cet appareil. Actuellement : $style';
  }

  @override
  String get uiKitLiteTitle => 'Léger';

  @override
  String get uiKitLiteBody =>
      'Surfaces pleines, sans flou. Le plus fluide sur les anciens téléphones et économe en batterie.';

  @override
  String get uiKitLiteFooter =>
      'Léger ne dessine pas de verre, il n\'y a donc rien à régler. Choisissez Givré pour façonner le verre vous-même.';

  @override
  String bulkForwardedToChats(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'transféré à $count discussions',
      one: 'transféré',
    );
    return '$_temp0';
  }

  @override
  String bulkSavedToPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count enregistrés dans Photos',
      one: 'enregistré dans Photos',
    );
    return '$_temp0';
  }

  @override
  String bulkDeletedMessages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count supprimés',
      one: 'supprimé',
    );
    return '$_temp0';
  }

  @override
  String get settingsHapticsLabel => 'Retour haptique';

  @override
  String get settingsHapticsSub =>
      'Tapotements et vibrations dans toute l\'app';

  @override
  String get settingsSearchKwHaptics =>
      'haptique vibration vibrer retour tactile';

  @override
  String get uiKitMaterialTitle => 'Material';

  @override
  String get uiKitMaterialBody =>
      'Le design propre à Android : des commandes Material 3 avec ondulations au toucher, aux couleurs de votre thème.';

  @override
  String get uiKitShaderTitle => 'Verre à shader';

  @override
  String get uiKitShaderBody =>
      'Une vraie lentille dessinée par le GPU, avec ses propres réglages de lumière et de réfraction. Sur téléphone uniquement.';

  @override
  String get uiKitShaderFooter =>
      'Le verre à shader est dessiné par le GPU sur chaque surface. Si l’app semble lourde ou chauffe, passez à Givré ou Léger.';

  @override
  String get shaderGlassHeader => 'Réglages du verre à shader';

  @override
  String get shaderGlassFullLensTitle => 'Réfraction de lentille complète';

  @override
  String get shaderGlassFullLensBody =>
      'Déforme vraiment tout ce qui est derrière le verre. Le plus beau, mais le plus gourmand en batterie. Désactivé sur les téléphones modestes et en économie d’énergie.';

  @override
  String get shaderGlassReset => 'Réinitialiser les réglages du verre à shader';

  @override
  String get shaderKnobLabelThickness => 'Épaisseur';

  @override
  String get shaderKnobHintThickness =>
      'L’épaisseur de la lentille. Plus elle est épaisse, plus elle déforme ce qui est derrière.';

  @override
  String get shaderKnobLabelBlur => 'Flou';

  @override
  String get shaderKnobHintBlur =>
      'De combien le fond est adouci derrière le verre.';

  @override
  String get shaderKnobLabelRefraction => 'Réfraction';

  @override
  String get shaderKnobHintRefraction =>
      'Indice de réfraction du verre. 1 correspond à l’air, plus haut plie davantage la lumière.';

  @override
  String get shaderKnobLabelChromatic => 'Aberration chromatique';

  @override
  String get shaderKnobHintChromatic =>
      'Sépare les couleurs sur le bord en une légère frange arc-en-ciel.';

  @override
  String get shaderKnobLabelLight => 'Intensité de la lumière';

  @override
  String get shaderKnobHintLight => 'L’éclat du reflet brillant sur le bord.';

  @override
  String get shaderKnobLabelAngle => 'Angle de la lumière';

  @override
  String get shaderKnobHintAngle =>
      'D’où vient la lumière, en degrés autour du verre.';

  @override
  String get shaderKnobLabelSaturation => 'Saturation';

  @override
  String get shaderKnobHintSaturation =>
      'Renforcement des couleurs de ce qui transparaît. 1 ne change rien.';

  @override
  String get shaderKnobLabelTint => 'Teinte';

  @override
  String get shaderKnobHintTint =>
      'À quel point le verre est voilé de blanc, ou de fumée sur les pages sombres.';

  @override
  String get shaderKnobLabelRim => 'Lumière du bord';

  @override
  String get shaderKnobHintRim => 'Un fin bord éclairé, plus lumineux en haut.';

  @override
  String get nativeScopeHeader => 'Commandes natives';

  @override
  String get nativeScopeEverythingTitle => 'Tout';

  @override
  String get nativeScopeEverythingBody =>
      'Boutons, interrupteurs, menus, champs et plus sont dessinés par iOS';

  @override
  String get nativeScopeTabBarTitle => 'Seulement la barre d\'onglets';

  @override
  String get nativeScopeTabBarBody =>
      'iOS dessine la barre d\'onglets, l\'app dessine le reste';

  @override
  String get controlsLabTitle => 'Labo des commandes';

  @override
  String get nativeRideAlongTitle => 'Le verre suit les pages';

  @override
  String get nativeRideAlongOnBody =>
      'Les boutons restent en vrai verre pendant qu\'une page ou une feuille glisse.';

  @override
  String get nativeRideAlongOffBody =>
      'Les boutons passent à une copie pendant qu\'une page ou une feuille glisse, puis reviennent.';

  @override
  String get glassInteractiveTitle => 'Verre interactif';

  @override
  String get glassInteractiveBody =>
      'Le verre réagit à votre doigt : il s’enfonce, s’étire et s’illumine là où vous touchez.';

  @override
  String get glassExperimentalTag => 'Expérimental';

  @override
  String feedNavBadgeSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouveautés de vos amis',
      one: '1 nouveauté de vos amis',
    );
    return '$_temp0';
  }

  @override
  String feedActivityNewPill(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouvelles',
      one: '1 nouvelle',
    );
    return '$_temp0';
  }

  @override
  String get bananaSheetTitle => 'Bananes';

  @override
  String bananaBalance(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bananes',
      one: '1 banane',
      zero: 'Pas encore de bananes',
    );
    return '$_temp0';
  }

  @override
  String get bananaForGuess => 'Un essai de plus';

  @override
  String get bananaForHint => 'Un indice de plus';

  @override
  String get bananaForUndo => 'Annuler ton coup';

  @override
  String get bananaForContinue => 'Se relever, santé au max';

  @override
  String bananaForStreak(int count) {
    return 'Garde ta série de $count jours';
  }

  @override
  String bananaUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Utiliser $count bananes',
      one: 'Utiliser 1 banane',
    );
    return '$_temp0';
  }

  @override
  String bananaWatch(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Regarde une vidéo, gagne $count bananes',
      one: 'Regarde une vidéo, gagne 1 banane',
    );
    return '$_temp0';
  }

  @override
  String bananaBonusIn(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Encore $count vidéos avant la banane double',
      one: 'Cette vidéo rapporte double',
    );
    return '$_temp0';
  }

  @override
  String get bananaFree => 'Prends ta banane gratuite du jour';

  @override
  String get bananaAdsDone =>
      'C’est fini pour les vidéos aujourd’hui. Il y en aura d’autres demain.';

  @override
  String get bananaNoVideo =>
      'Aucune vidéo pour l’instant. Réessaie dans une minute.';

  @override
  String get bananaLate => 'Ta banane arrive. Elle apparaîtra dans un instant.';

  @override
  String bananaGot(int count) {
    return '+$count';
  }

  @override
  String bananasSheetUnlockTitle(String name) {
    return 'Débloquer $name';
  }

  @override
  String bananasSheetAskTitle(String name) {
    return 'Tu veux $name ?';
  }

  @override
  String get bananasSheetForever =>
      'À toi pour toujours, sur tous tes appareils.';

  @override
  String get bananasSheetYourBananas => 'Tes bananes';

  @override
  String bananasSheetAfter(int count) {
    return 'Après le déblocage : 🍌 $count';
  }

  @override
  String bananasSheetShort(int count) {
    return 'Il te manque 🍌 $count.';
  }

  @override
  String get bananasSheetGetBananas => 'Obtenir des bananes';

  @override
  String get bananasSheetFirstPick => 'Utiliser mon premier choix offert';

  @override
  String get bananasSheetFirstPickNote =>
      'Ton premier combattant ou décor est offert.';

  @override
  String bananasSheetBundleHint(int count, String name, int price) {
    return 'Ou prends les $count dans $name pour 🍌 $price';
  }

  @override
  String get bananasSheetOwned => 'Tu l’as déjà.';

  @override
  String bananasSheetUnlocked(String name) {
    return '$name est à toi !';
  }

  @override
  String get bananasSheetFailed => 'Ça n’a pas marché. Réessaie.';

  @override
  String get bananasAskBody =>
      'Demande à papa ou maman. Ils recevront un message.';

  @override
  String get bananasAskNoteHint => 'Ajoute un mot (facultatif)';

  @override
  String get bananasAskButton => 'Demander à un adulte';

  @override
  String get bananasAskWaiting => 'Demande envoyée, en attente d’un adulte';

  @override
  String bananasAskOwn(int have, int price) {
    return 'Ou utilise les tiens : tu as 🍌 $have sur $price';
  }

  @override
  String get bananasAskOwnButton => 'Débloquer avec mes bananes';

  @override
  String get bananasAskSent => 'Demandé ! Un adulte va recevoir un message.';

  @override
  String get bananasAskTooMany => 'Tu as déjà 3 demandes en attente.';

  @override
  String get bananasAskCooldown =>
      'Un adulte a dit pas maintenant. Réessaie demain.';

  @override
  String get bananasAskOff => 'Les demandes sont désactivées pour ton compte.';

  @override
  String get bananasShopTitle => 'Boutique à bananes';

  @override
  String get bananasShopRowSub => 'Combattants, décors, styles, jeux';

  @override
  String get bananasShopGetMore => 'Obtenir plus de bananes';

  @override
  String get bananasShopPacks => 'Packs de bananes';

  @override
  String get bananasShopFirstDouble => 'Ton premier pack compte double.';

  @override
  String get bananasShopRibbon => 'Bananes ×2';

  @override
  String get bananasShopEarn => 'Ou gagne-les';

  @override
  String get bananasShopEarnRow =>
      'Regarde une vidéo ou récupère la banane du jour';

  @override
  String get bananasShopAppOnly =>
      'Les packs se vendent dans l’app MonkeyHub sur ton téléphone. Tes bananes fonctionnent aussi ici.';

  @override
  String get bananasShopChild =>
      'Les bananes viennent des vidéos, de la banane du jour et de tes parents.';

  @override
  String get bananasShopNoPacks =>
      'Les packs ne sont pas disponibles pour le moment. Réessaie dans un instant.';

  @override
  String get bananasShopFailed => 'L’achat n’a pas abouti.';

  @override
  String get bananasShopLate => 'Merci ! Tes bananes arrivent.';

  @override
  String get bananasShopUnlocks => 'Déblocages';

  @override
  String get bananasShopFirstPickTitle => 'Choisis ton premier déblocage';

  @override
  String get bananasShopFirstPickSub =>
      'N’importe quel combattant ou décor, offert';

  @override
  String get bananasShopFree => 'Offert';

  @override
  String get bananasShopOwned => 'Possédé';

  @override
  String bananasShopOwnedCount(int owned, int total) {
    return '$owned sur $total';
  }

  @override
  String bananasShopWelcome(int count) {
    return '+$count bananes de bienvenue';
  }

  @override
  String get bananasPackHandful => 'Poignée';

  @override
  String get bananasPackBasket => 'Panier';

  @override
  String get bananasPackCrate => 'Caisse';

  @override
  String get bananasPackTree => 'Arbre';

  @override
  String get bananasPackJungle => 'Jungle';

  @override
  String get bananasGroupFighters => 'Combattants de Jungle Fist';

  @override
  String get bananasGroupStages => 'Décors de Jungle Fist';

  @override
  String get bananasGroupLooks => 'Styles de Jungle Fist';

  @override
  String get bananasGroupGames => 'Jeux de chat';

  @override
  String get bananasGroupBundles => 'Lots';

  @override
  String get bananasBundleAnimals => 'Combattants animaux';

  @override
  String get bananasBundleLegends => 'Combattants légendaires';

  @override
  String get bananasBundleStages => 'Tous les décors';

  @override
  String get bananasBundleLooks => 'Les deux styles';

  @override
  String get bananasBundleFist => 'Jungle Fist au complet';

  @override
  String get bananasBundleGamenight => 'Soirée jeux';

  @override
  String get bananasStageTemple => 'Temple';

  @override
  String get bananasStageNeon => 'Néon';

  @override
  String get bananasStageAurora => 'Aurore';

  @override
  String get bananasStageCanyon => 'Canyon';

  @override
  String get bananasStageDeck => 'Pont';

  @override
  String get bananaPhoneOnly =>
      'Les bananes se gagnent avec de courtes vidéos dans l’app sur téléphone. Celles que tu as marchent aussi ici.';

  @override
  String get bananaLimit => 'Ce puzzle ne donne pas plus.';

  @override
  String get puzzleOutOfGuessesTitle => 'Plus d’essais';

  @override
  String puzzleOutOfGuessesBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Le code reste caché. Chaque banane donne un essai de plus, jusqu’à $count.',
      one: 'Le code reste caché. Un dernier essai peut encore se débloquer.',
    );
    return '$_temp0';
  }

  @override
  String get puzzleBuyGuess => 'Un essai de plus';

  @override
  String get puzzleShowAnswer => 'Voir le code';

  @override
  String get gameHintsOutTitle => 'Plus d’indices gratuits';

  @override
  String get streakSaveTitle => 'Sauve ta série';

  @override
  String streakSaveBody(int count) {
    return 'Tu n’as pas joué hier. Joue aujourd’hui et 2 bananes gardent ta série de $count jours.';
  }

  @override
  String get chatFolderTabAll => 'Tous';

  @override
  String get chatFolderAllChats => 'Tous les chats';

  @override
  String get chatFolderEditFolders => 'Modifier les dossiers';

  @override
  String get chatFolderAddFolder => 'Ajouter un dossier';

  @override
  String get chatFolderEdit => 'Modifier le dossier';

  @override
  String get chatFolderNew => 'Nouveau dossier';

  @override
  String get chatFolderDelete => 'Supprimer le dossier';

  @override
  String chatFolderDeleteTitle(String name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String get chatFolderDeleteBody =>
      'Tes chats restent où ils sont. Seul le dossier disparaît.';

  @override
  String get chatFoldersTitle => 'Dossiers de discussion';

  @override
  String get chatFoldersIntro =>
      'Range tes chats dans des dossiers et passe de l\'un à l\'autre avec les onglets au-dessus de ta liste.';

  @override
  String get chatFoldersMine => 'Mes dossiers';

  @override
  String get chatFoldersCreate => 'Créer un dossier';

  @override
  String chatFoldersUsed(int count, int max) {
    return '$count dossiers sur $max utilisés';
  }

  @override
  String chatFoldersCapReached(int max) {
    return 'Tu as $max dossiers, le maximum possible. Supprime-en un pour en créer un autre.';
  }

  @override
  String get chatFoldersReorderHint =>
      'Fais glisser pour réordonner. Les dossiers se synchronisent sur tous tes appareils.';

  @override
  String get chatFoldersRecommended => 'Recommandés';

  @override
  String get chatFoldersAddSuggested => 'Ajouter';

  @override
  String get chatFolderSuggestUnread => 'Non lus';

  @override
  String get chatFolderSuggestUnreadSub =>
      'Les nouveaux messages de tous tes chats';

  @override
  String get chatFolderSuggestPersonal => 'Perso';

  @override
  String get chatFolderSuggestPersonalSub => 'Messages directs uniquement';

  @override
  String get chatFolderSuggestGroups => 'Groupes';

  @override
  String get chatFolderSuggestGroupsSub => 'Chats de groupe uniquement';

  @override
  String get chatFoldersShowTags => 'Afficher les étiquettes de dossier';

  @override
  String get chatFoldersShowTagsSub =>
      'Noms de dossier sur les chats de Tous les chats';

  @override
  String chatFolderChatCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count chats',
      one: '1 chat',
      zero: 'Aucun chat',
    );
    return '$_temp0';
  }

  @override
  String get chatFolderNameHeader => 'Nom du dossier';

  @override
  String get chatFolderNamePlaceholder => 'Nom du dossier';

  @override
  String get chatFolderIcon => 'Icône';

  @override
  String get chatFolderIconNone => 'Aucune';

  @override
  String get chatFolderIncluded => 'Chats inclus';

  @override
  String get chatFolderIncludedFooter =>
      'Choisis des chats ou des types de chat à afficher dans ce dossier.';

  @override
  String get chatFolderAddChats => 'Ajouter des chats';

  @override
  String get chatFolderExcluded => 'Chats exclus';

  @override
  String get chatFolderExcludedFooter =>
      'Choisis des chats ou des types de chat qui n\'apparaîtront jamais dans ce dossier.';

  @override
  String get chatFolderExcludeChats => 'Exclure des chats';

  @override
  String get chatFolderTypeDms => 'Messages directs';

  @override
  String get chatFolderTypeGroups => 'Groupes';

  @override
  String get chatFolderTypeMuted => 'En sourdine';

  @override
  String get chatFolderTypeRead => 'Lus';

  @override
  String get chatFolderTypeArchived => 'Archivés';

  @override
  String chatFolderShowMore(int count) {
    return 'Afficher $count de plus';
  }

  @override
  String get chatFolderTagHeader => 'Couleur de l\'étiquette';

  @override
  String get chatFolderTagFooter =>
      'L\'étiquette affiche le nom de ce dossier sur ses chats dans Tous les chats.';

  @override
  String get chatFolderTagNone => 'Sans étiquette';

  @override
  String get chatFolderSave => 'Enregistrer';

  @override
  String get chatFolderCancel => 'Annuler';

  @override
  String get chatFolderNeedsChats =>
      'Ajoute au moins un chat ou un type de chat.';

  @override
  String get chatFolderSaveFailed =>
      'Impossible d\'enregistrer le dossier. Réessaie.';

  @override
  String chatFolderRoomsCap(int max) {
    return 'Un dossier peut contenir jusqu\'à $max chats choisis à la main.';
  }

  @override
  String get chatFolderPickIncludeTitle => 'Inclure des chats';

  @override
  String get chatFolderPickExcludeTitle => 'Exclure des chats';

  @override
  String get chatFolderPickTypes => 'Types de chat';

  @override
  String get chatFolderPickChats => 'Chats';

  @override
  String get chatFolderPickSearch => 'Rechercher des chats';

  @override
  String chatFolderPickCount(int count, int max) {
    return '$count chats sur $max choisis';
  }

  @override
  String get chatFolderPickDone => 'Terminé';

  @override
  String get chatRowActionMenuAddToFolder => 'Ajouter au dossier';

  @override
  String get chatRowActionMenuRemoveFromFolder => 'Retirer du dossier';

  @override
  String chatFolderAddedToast(String name) {
    return 'Ajouté à $name';
  }

  @override
  String chatFolderRemovedToast(String name) {
    return 'Retiré de $name';
  }

  @override
  String get chatFolderEmptyTitle => 'Pas encore de chats ici';

  @override
  String get chatFolderEmptyBody =>
      'Les chats qui correspondent à ce dossier apparaîtront ici.';

  @override
  String get tabMenuHideCalls => 'Masquer l\'onglet Appels';

  @override
  String get tabMenuCallsHiddenToast =>
      'Onglet Appels masqué. Retrouve-le dans Réglages > Navigation.';

  @override
  String get ageSheetTitle => 'Quand es-tu né(e) ?';

  @override
  String get ageSheetBodySignUp =>
      'Ta date de naissance reste privée. Nous ne l’affichons jamais sur ton profil et ne la partageons avec personne. Nous l’utilisons uniquement pour vérifier que MonkeyHub convient à ton âge.';

  @override
  String get ageSheetBodyExisting =>
      'Pour continuer à utiliser MonkeyHub, indique-nous le mois et l’année de ta naissance. Cela reste privé : nous ne l’affichons jamais sur ton profil, ne le partageons avec personne et l’utilisons uniquement pour vérifier que MonkeyHub convient à ton âge.';

  @override
  String get ageMonthLabel => 'Mois';

  @override
  String get ageYearLabel => 'Année';

  @override
  String get ageContinue => 'Continuer';

  @override
  String get ageConfirmTitle => 'C’est bien ça ?';

  @override
  String ageConfirmBody(String month, String year, String age) {
    return 'Tu es né(e) en $month $year, tu as donc $age ans. Tu ne pourras pas le modifier plus tard.';
  }

  @override
  String get ageConfirmChange => 'Modifier';

  @override
  String get ageConfirmYes => 'Oui, c’est bien ça';

  @override
  String get ageTooYoungTitle => 'MonkeyHub est pour les 9 ans et plus';

  @override
  String get ageTooYoungBody =>
      'Tu ne peux pas encore créer de compte. Nous serons là quand tu seras plus grand(e) !';

  @override
  String get ageNeedsGuardianTitle => 'Demande à un parent';

  @override
  String get ageNeedsGuardianBody =>
      'Pour utiliser MonkeyHub avant tes 13 ans, un parent doit te créer un compte familial depuis son propre compte MonkeyHub.';

  @override
  String get ageGateOk => 'OK';

  @override
  String get ageWrongContactSupport => 'Mon âge est faux';

  @override
  String authErrorAgeRestricted(String email) {
    return 'Ce compte est en pause car il appartient à une personne de moins de 13 ans. Un parent peut te créer un compte familial. Si ton âge est faux, écris à $email.';
  }

  @override
  String get authErrorAgeInvalid =>
      'Cette date ne semble pas correcte. Vérifie le mois et l’année.';

  @override
  String get continueAsTitle => 'Bon retour';

  @override
  String get continueAsIntro =>
      'Ton compte est enregistré dans le compte Apple ou Google de cet appareil, tu peux reprendre ici. Aucun code nécessaire.';

  @override
  String continueAsButton(String name) {
    return 'Continuer en tant que $name';
  }

  @override
  String get continueAsOther => 'Utiliser un autre compte';

  @override
  String get continueAsFailed =>
      'Cette connexion enregistrée ne fonctionne plus. Demande un nouveau code à un adulte.';

  @override
  String get requestIgnoreButton => 'Ignorer';

  @override
  String get requestIgnoredToast =>
      'Déplacée dans Ignorées. La personne n\'est pas prévenue.';

  @override
  String get requestUndo => 'Annuler';

  @override
  String get requestsIgnoredRowTitle => 'Ignorées';

  @override
  String get requestsIgnoredRowSubtitle =>
      'Hors de ta boîte. Pour l\'autre personne, elle est toujours en attente.';

  @override
  String get ignoredRequestsTitle => 'Demandes ignorées';

  @override
  String ignoredRequestsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count demandes',
      one: '1 demande',
    );
    return '$_temp0';
  }

  @override
  String get ignoredRequestsExplainer =>
      'Personne ne sait que tu l\'as ignorée, et aucune nouvelle demande ne peut être envoyée tant que celle-ci attend. Accepte-la quand tu veux, ou supprime-la définitivement.';

  @override
  String get ignoredRequestsEmpty => 'Rien d\'ignoré';

  @override
  String get requestRestoreButton => 'Remettre';

  @override
  String get requestDeleteButton => 'Supprimer';

  @override
  String get requestDeleteConfirmHeadline => 'Supprimer cette demande ?';

  @override
  String get requestDeleteConfirmBody =>
      'Elle disparaît définitivement et tu ne pourras plus l\'accepter. La personne n\'est pas prévenue et peut en envoyer une nouvelle.';

  @override
  String get requestActionFailed => 'Ça n\'a pas marché. Réessaie.';

  @override
  String get bananasShopUnlock => 'Débloquer';

  @override
  String get bananasShopSpend => 'Dépense tes bananes';

  @override
  String get bananasTabFighters => 'Combattants';

  @override
  String get bananasTabStages => 'Arènes';

  @override
  String get bananasTabLooks => 'Styles';

  @override
  String get bananasTabBundles => 'Lots';

  @override
  String get bananasShopTryOn => 'Essayer';

  @override
  String get accountMergeTitle => 'Fusionner les comptes';

  @override
  String accountMergeSubtitle(String provider, String username) {
    return 'Cette connexion $provider appartient déjà à @$username. En faire un seul compte ?';
  }

  @override
  String get accountMergeKeepHeader => 'Quel compte garder ?';

  @override
  String get accountMergeSignedInHere => 'Connecté ici';

  @override
  String accountMergeSince(String date) {
    return 'Depuis $date';
  }

  @override
  String accountMergeChats(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count discussions',
      one: '1 discussion',
      zero: 'Aucune discussion',
    );
    return '$_temp0';
  }

  @override
  String accountMergeChatsCapped(int count) {
    return '$count+ discussions';
  }

  @override
  String accountMergeFriends(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count amis',
      one: '1 ami',
      zero: 'Pas encore d\'amis',
    );
    return '$_temp0';
  }

  @override
  String accountMergeFriendsCapped(int count) {
    return '$count+ amis';
  }

  @override
  String get accountMergeWhatMoves =>
      'Tout passe sur le compte que vous gardez : discussions, amis, photos, moments, records de jeux, bananes et connexions. L\'autre compte est ensuite supprimé.';

  @override
  String get accountMergeKeptKeeps =>
      'Le compte gardé conserve son nom d\'utilisateur et son mot de passe. Deux discussions avec la même personne n\'en font plus qu\'une.';

  @override
  String accountMergeAction(String username) {
    return 'Garder @$username et fusionner';
  }

  @override
  String accountMergeKeepSemantic(String username) {
    return 'Garder @$username';
  }

  @override
  String accountMergeConfirmHeadline(String username) {
    return 'Supprimer @$username ?';
  }

  @override
  String accountMergeConfirmBodyStay(String from, String to) {
    return 'Tout le contenu de @$from passe d\'abord sur @$to, puis @$from est supprimé.';
  }

  @override
  String accountMergeConfirmBodySwitch(String from, String to) {
    return 'Tout le contenu de @$from passe d\'abord sur @$to, puis @$from est supprimé. Cet appareil bascule sur @$to.';
  }

  @override
  String get accountMergeConfirmAction => 'Fusionner';

  @override
  String accountMergeStartedToast(String username) {
    return 'Fusion de @$username dans ce compte. Les discussions et les amis arrivent dans la minute.';
  }

  @override
  String get authErrorMergeOfferGone =>
      'Cette proposition de fusion a expiré. Associez à nouveau le compte pour fusionner.';

  @override
  String get authErrorSocialProofMismatch =>
      'Ce n\'est pas le compte Apple ou Google utilisé pour se connecter à ce compte.';

  @override
  String get authErrorMergeRefused =>
      'Ces deux comptes ne peuvent pas être fusionnés.';

  @override
  String get linkedAccountsProofTitle => 'Confirmez votre identité';

  @override
  String get linkedAccountsProofSubtitle =>
      'Reconnectez-vous avec le compte que vous utilisez ici, pour que personne d\'autre ne puisse y ajouter une connexion.';

  @override
  String get privacyEncryptionHeader => 'Chiffrement (bêta)';

  @override
  String get privacyEncryptedDmsTitle =>
      'Messages privés chiffrés de bout en bout';

  @override
  String get privacyEncryptedDmsDesc =>
      'Rends les nouvelles conversations en tête à tête privées : seuls toi et ton ami pouvez les lire. Vous avez tous les deux besoin de cette mise à jour, et elle s\'active conversation par conversation quand les deux appareils sont prêts.';

  @override
  String get e2eeCouldntDecrypt => 'Impossible de déchiffrer ce message';

  @override
  String get e2eeLockLabel => 'Chiffré de bout en bout';

  @override
  String get e2eeKeyTitle => 'Clé de chiffrement';

  @override
  String get e2eeKeyStateReady => 'Sur cet appareil';

  @override
  String get e2eeKeyStateNeedsLink => 'À associer';

  @override
  String get e2eeKeyStateWorking => 'Préparation';

  @override
  String get e2eeKeyNeedsLinkDesc =>
      'Ton compte a déjà une clé de chiffrement sur un autre appareil. Associe cet appareil, ou restaure la clé avec ta phrase de récupération, pour utiliser les discussions chiffrées.';

  @override
  String get e2eeKeyBackedUp => 'Sauvegardée avec ta phrase de récupération';

  @override
  String get e2eeKeyNotBackedUp =>
      'Pas de sauvegarde. Touche pour utiliser ta phrase de récupération.';

  @override
  String get e2eeActionRestore => 'Restaurer avec la phrase de récupération';

  @override
  String get e2eeActionLink => 'Associer avec un autre appareil';

  @override
  String get e2eeActionReset => 'Réinitialiser le chiffrement';

  @override
  String get e2eeActionBackup => 'Sauvegarder avec la phrase de récupération';

  @override
  String get e2eeRestoreBody =>
      'Saisis les 12 mots que tu as notés à la création de ton compte.';

  @override
  String get e2eeBackupBody =>
      'Saisis ta phrase de récupération. Elle protège ta clé de chiffrement pour que tu puisses la restaurer sur un nouvel appareil. La phrase ne quitte jamais cet appareil.';

  @override
  String get e2eePhraseHint => '12 mots';

  @override
  String get e2eeRestoreButton => 'Restaurer';

  @override
  String get e2eeBackupButton => 'Sauvegarder';

  @override
  String get e2eeErrBadFormat =>
      'Ce n\'est pas une phrase de récupération. Elle compte 12 mots.';

  @override
  String get e2eeErrWrongPhrase =>
      'Cette phrase ne correspond pas à ce compte.';

  @override
  String get e2eeErrNoBackup =>
      'Il n\'y a pas encore de sauvegarde. Associe un autre appareil ou réinitialise le chiffrement.';

  @override
  String get e2eeErrNotHolder => 'Cet appareil n\'a pas ta clé de chiffrement.';

  @override
  String get e2eeErrMismatch => 'Cette clé n\'appartient pas à ce compte.';

  @override
  String get e2eeErrGeneric => 'Une erreur s\'est produite. Réessaie.';

  @override
  String get e2eeLinkTitle => 'Associer cet appareil';

  @override
  String get e2eeLinkBody =>
      'Sur un appareil où tu es connecté, ouvre Appareils, touche Associer un appareil et scanne ce code.';

  @override
  String get e2eeLinkWaiting => 'En attente d\'approbation';

  @override
  String get e2eeLinkDenied => 'L\'autre appareil a refusé.';

  @override
  String get e2eeLinkExpired => 'Le code a expiré. Réessaie.';

  @override
  String get e2eeKeyReadyToast =>
      'Cet appareil peut maintenant lire tes discussions chiffrées.';

  @override
  String get e2eeBackupDone => 'Sauvegarde de récupération enregistrée';

  @override
  String get e2eeResetTitle => 'Réinitialiser le chiffrement ?';

  @override
  String get e2eeResetBody =>
      'Tu obtiens une nouvelle clé de chiffrement. Tes contacts verront que ta clé a changé. Les messages chiffrés déjà présents sur tes autres appareils y restent lisibles, mais cet appareil ne pourra pas les lire. Ne le fais que si tu n\'as aucun autre appareil ni phrase de récupération.';

  @override
  String get e2eeResetButton => 'Réinitialiser le chiffrement';

  @override
  String get e2eeResetDone => 'Chiffrement réinitialisé';

  @override
  String get e2eeLinkApproverNoKey =>
      'Cet appareil n\'a pas ta clé de chiffrement, il ne peut donc pas en associer un autre.';

  @override
  String get safetyNumberRow => 'Numéro de sécurité';

  @override
  String get safetyVerifyTitle => 'Vérifier le numéro de sécurité';

  @override
  String safetyVerifySubtitle(String name) {
    return 'Comparez ces numéros avec $name en personne ou lors d\'un appel de confiance. S\'ils correspondent, personne entre vous ne peut lire votre discussion.';
  }

  @override
  String get safetyMarkVerified => 'Marquer comme vérifié';

  @override
  String get safetyVerifiedValue => 'Vérifié';

  @override
  String get safetyNeedsKeys =>
      'Les numéros de sécurité apparaissent quand vous avez tous les deux activé les MD chiffrés.';

  @override
  String get safetyQrCaption => 'Numéro en code QR';

  @override
  String safetyChangedBanner(String name) {
    return 'Le numéro de sécurité avec $name a changé';
  }

  @override
  String get safetyChangedReview => 'Examiner';

  @override
  String get e2eeChatNotice =>
      'Les messages et les appels sont chiffrés de bout en bout. Personne en dehors de cette discussion ne peut les lire. Touchez pour vérifier.';

  @override
  String get safetyEncryptionRow => 'Chiffrement';

  @override
  String get safetyEncryptionSubtitle =>
      'Les messages et les appels sont chiffrés de bout en bout. Touchez pour vérifier.';

  @override
  String safetyExplain(String name) {
    return 'Pour vérifier que votre discussion avec $name est chiffrée de bout en bout, comparez ce numéro avec le sien en personne, ou scannez son code.';
  }

  @override
  String get safetyScanCode => 'Scanner le code';

  @override
  String get safetyScanHint => 'Pointez la caméra vers le code sur son écran.';

  @override
  String safetyScanMatch(String name) {
    return 'Les codes correspondent. Votre discussion avec $name est chiffrée de bout en bout.';
  }

  @override
  String get safetyScanMismatch =>
      'Les codes ne correspondent pas. Votre discussion n\'est peut-être pas sécurisée. Comparez de nouveau les numéros en personne.';

  @override
  String get safetyScanNoCamera =>
      'Pas de caméra ici. Comparez les numéros à l\'œil.';

  @override
  String get callEmojiSemantic => 'Emojis de vérification de l\'appel';

  @override
  String get callEmojiTitle => 'Chiffré de bout en bout';

  @override
  String callEmojiBody(String name) {
    return 'Si ces emojis sont les mêmes sur l\'écran de $name, cet appel est chiffré de bout en bout.';
  }

  @override
  String get momentComposerAddLink => 'Ajouter un lien';

  @override
  String get momentComposerRemoveLink => 'Retirer le lien';

  @override
  String get momentComposerErrorBadLink =>
      'Ce lien ne semble pas correct. Vérifie-le et réessaie.';

  @override
  String get momentViewerOpenLink => 'Ouvrir le lien';

  @override
  String get fileViewerEdit => 'Modifier';

  @override
  String get fileViewerDone => 'OK';

  @override
  String get fileViewerFind => 'Rechercher dans le document';

  @override
  String get fileViewerMore => 'Plus';

  @override
  String get fileViewerShare => 'Partager ou enregistrer';

  @override
  String get fileViewerOpenNative => 'Ouvrir dans Coup d’œil';

  @override
  String get fileViewerSendCopy =>
      'Envoyer la copie modifiée dans la discussion';

  @override
  String get fileViewerSaveCopy => 'Enregistrer la copie modifiée';

  @override
  String get fileViewerRevert => 'Revenir à l’original';

  @override
  String get fileViewerEditedTag => 'Modifié';

  @override
  String fileViewerEditedName(String name) {
    return '$name (modifié)';
  }

  @override
  String get fileViewerCloseTitle => 'Conserver vos modifications ?';

  @override
  String get fileViewerCloseMessage =>
      'Le fichier dans la discussion ne change pas. Envoyez ou enregistrez une copie pour garder vos modifications.';

  @override
  String get fileViewerDiscard => 'Abandonner les modifications';

  @override
  String get fileViewerKeepEditing => 'Continuer à modifier';

  @override
  String get fileViewerSent => 'Envoyé dans la discussion';

  @override
  String get fileViewerFindHint => 'Rechercher';

  @override
  String fileViewerFindCount(int current, int total) {
    return '$current sur $total';
  }

  @override
  String get fileViewerFindNone => 'Aucun résultat';

  @override
  String get fileViewerFindPrevious => 'Résultat précédent';

  @override
  String get fileViewerFindNext => 'Résultat suivant';

  @override
  String get fileViewerNoPreviewTitle => 'Aucun aperçu pour ce fichier';

  @override
  String fileViewerNoPreviewMessage(String type) {
    return 'Les fichiers $type ne peuvent pas encore s’afficher ici. Partagez-le pour l’ouvrir dans une autre app.';
  }

  @override
  String get fileViewerTryAgain => 'Réessayer';

  @override
  String fileViewerCopyTooBig(String size) {
    return 'La copie modifiée dépasse $size, elle est trop lourde pour être envoyée.';
  }

  @override
  String fileViewerSheetRows(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString lignes',
      one: '1 ligne',
    );
    return '$_temp0';
  }

  @override
  String fileViewerSheetColumns(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString colonnes',
      one: '1 colonne',
    );
    return '$_temp0';
  }

  @override
  String get fileViewerSheetFirstRowHeader =>
      'La première ligne est l\'en-tête';

  @override
  String get fileViewerSheetAddRow => 'Ajouter une ligne';

  @override
  String get fileViewerSheetEmpty => 'Ce fichier est vide';

  @override
  String get fileViewerJsonTree => 'Arbre';

  @override
  String get fileViewerJsonSource => 'Source';

  @override
  String get fileViewerJsonExpandAll => 'Tout développer';

  @override
  String get fileViewerJsonCollapseAll => 'Tout réduire';

  @override
  String get fileViewerJsonCopyValue => 'Copier la valeur';

  @override
  String get fileViewerJsonCopyPath => 'Copier le chemin';

  @override
  String get fileViewerJsonCopied => 'Copié';

  @override
  String get fileViewerJsonInvalid => 'JSON non valide';

  @override
  String fileViewerJsonInvalidAt(String message, int line, int column) {
    return '$message (ligne $line, colonne $column)';
  }

  @override
  String fileViewerArchiveFiles(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString fichiers',
      one: '1 fichier',
    );
    return '$_temp0';
  }

  @override
  String fileViewerArchiveItems(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString éléments',
      one: '1 élément',
    );
    return '$_temp0';
  }

  @override
  String get fileViewerArchiveRoot => 'Archive';

  @override
  String get fileViewerArchiveEmpty => 'Cette archive est vide';

  @override
  String get fileViewerArchiveNoMatch => 'Aucun fichier ne correspond';

  @override
  String get fileViewerArchiveCorrupt => 'Impossible de lire cette archive';

  @override
  String get fileViewerArchiveTooBig =>
      'Ce fichier est trop volumineux pour s\'ouvrir ici';

  @override
  String get fileViewerArchiveBomb =>
      'Non ouvert : ce fichier se décompresse bien au-delà de sa taille compressée';

  @override
  String get fileViewerArchiveEncrypted =>
      'Ce fichier est protégé par mot de passe et ne peut pas encore être ouvert';

  @override
  String get fileViewerArchiveOpenFailed => 'Impossible d\'ouvrir ce fichier';

  @override
  String fileViewerPdfPageOfTotal(int page, int total) {
    return 'Page $page sur $total';
  }

  @override
  String get fileViewerPdfContents => 'Sommaire';

  @override
  String get fileViewerPdfPages => 'Pages';

  @override
  String get fileViewerPdfPasswordTitle => 'Mot de passe requis';

  @override
  String get fileViewerPdfPasswordBody =>
      'Ce PDF est protégé. Saisis son mot de passe pour l’ouvrir.';

  @override
  String get fileViewerPdfPasswordHint => 'Mot de passe';

  @override
  String get fileViewerPdfPasswordOpen => 'Ouvrir';

  @override
  String get fileViewerPdfPasswordWrong =>
      'Ce mot de passe n’est pas le bon. Réessaie.';

  @override
  String get fileViewerPdfCantOpenTitle => 'Impossible d’ouvrir ce PDF';

  @override
  String get fileViewerPdfCantOpenBody =>
      'Le fichier est peut-être endommagé ou dans un format non pris en charge.';

  @override
  String get fileViewerPdfEnterPassword => 'Saisir le mot de passe';

  @override
  String get fileViewerPdfScrubber => 'Parcourir les pages';

  @override
  String fileViewerPdfPageLabel(int page) {
    return 'Page $page';
  }

  @override
  String get fileViewerTextWrapOn => 'Retour à la ligne';

  @override
  String get fileViewerTextWrapOff => 'Ne pas couper les lignes';

  @override
  String fileViewerTextStatus(String encoding, int lines) {
    final intl.NumberFormat linesNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String linesString = linesNumberFormat.format(lines);

    String _temp0 = intl.Intl.pluralLogic(
      lines,
      locale: localeName,
      other: '$linesString lignes',
      one: '1 ligne',
    );
    return '$encoding · $_temp0';
  }

  @override
  String get fileViewerMdContents => 'Sommaire';

  @override
  String get fileViewerMdWrite => 'Écrire';

  @override
  String get fileViewerMdPreview => 'Aperçu';

  @override
  String get fileViewerMdImageUnavailable => 'Image indisponible';

  @override
  String get fileViewerMdToolBold => 'Gras';

  @override
  String get fileViewerMdToolItalic => 'Italique';

  @override
  String get fileViewerMdToolHeading => 'Titre';

  @override
  String get fileViewerMdToolBullets => 'Liste à puces';

  @override
  String get fileViewerMdToolNumbered => 'Liste numérotée';

  @override
  String get fileViewerMdToolTasks => 'Liste de tâches';

  @override
  String get fileViewerMdToolLink => 'Lien';

  @override
  String get fileViewerMdToolCode => 'Code';

  @override
  String get fileViewerMdToolQuote => 'Citation';

  @override
  String get fileViewerMdToolUndo => 'Annuler';

  @override
  String get fileViewerMdToolRedo => 'Rétablir';

  @override
  String get sendOptionSchedule => 'Programmer…';

  @override
  String get whisperAction => 'Chuchoter…';

  @override
  String whisperTo(String names) {
    return 'Chuchoter à $names';
  }

  @override
  String get whisperPickerTitle => 'Chuchoter à';

  @override
  String get whisperEveryoneBut => 'Tous sauf…';

  @override
  String get whisperWontSee => 'ne le verra pas';

  @override
  String get whisperRecent => 'Récents';

  @override
  String get whisperSearchHint => 'Rechercher des personnes';

  @override
  String whisperSummarySee(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names le verront.',
      one: '$names le verra.',
    );
    return '$_temp0';
  }

  @override
  String whisperSummaryWont(int count, String names) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$names ne le verront pas.',
      one: '$names ne le verra pas.',
    );
    return '$_temp0';
  }

  @override
  String get whisperSummaryNone => 'Choisis qui peut le voir.';

  @override
  String get whisperSummaryEveryone =>
      'Ça fait tout le monde. Envoyer normalement ?';

  @override
  String get whisperSendEveryone => 'Envoyer à tous';

  @override
  String whisperButton(int count) {
    return 'Chuchoter à $count';
  }

  @override
  String whisperLaneTitle(String names) {
    return 'Chuchotement à $names';
  }

  @override
  String get whisperLaneHint => 'Eux seuls voient ces messages';

  @override
  String get whisperFirstUse =>
      'Caché à tous les autres ici. Ils peuvent quand même faire une capture d\'écran.';

  @override
  String get whisperGotIt => 'Compris';

  @override
  String whisperBubbleHeaderTheirs(String names) {
    return 'Chuchotement pour toi et $names';
  }

  @override
  String get whisperBubbleHeaderYou => 'Chuchotement pour toi';

  @override
  String get whisperNeedsUpdate => 'Nécessite la dernière version de l\'app';

  @override
  String whisperTyping(String name) {
    return '$name chuchote…';
  }

  @override
  String whisperLeft(String name) {
    return '$name n\'est plus dans le groupe';
  }

  @override
  String whisperNeedsUpdateName(String name) {
    return '$name doit mettre l\'app à jour';
  }

  @override
  String whisperBlockedName(String name) {
    return 'Tu ne peux pas chuchoter à $name';
  }

  @override
  String whisperSendWithout(String name) {
    return 'Envoyer sans $name';
  }

  @override
  String whisperSendOnly(String names) {
    return 'Envoyer à $names seulement';
  }

  @override
  String get whisperOff => 'Les chuchotements sont désactivés dans ce groupe';

  @override
  String get whisperSetting => 'Autoriser les chuchotements';

  @override
  String get whisperSettingFooter =>
      'Les membres peuvent envoyer des messages que seules les personnes choisies peuvent voir.';

  @override
  String get whisperSettingFooterSmall =>
      'Les membres peuvent envoyer des messages que seules les personnes choisies peuvent voir. Les chuchotements fonctionnent dès que le groupe compte 3 personnes ou plus.';

  @override
  String get whisperSettingsTitle => 'Chuchotements';

  @override
  String get whisperSettingsIconHeader => 'Icône';

  @override
  String get whisperSettingsBubbleHeader => 'Aspect de la bulle';

  @override
  String get whisperGlyphBubbles => 'Bulles penchées';

  @override
  String get whisperGlyphEar => 'Oreille';

  @override
  String get whisperGlyphHush => 'Chut';

  @override
  String get whisperStyleTinted => 'Teinté';

  @override
  String get whisperStyleEdge => 'Bordure seule';

  @override
  String get whisperSettingsFooter =>
      'Cela ne change que l\'apparence des chuchotements sur cet appareil, jamais ce qui est envoyé.';

  @override
  String get whisperPreviewText => 'Ne dis rien à Ali pour l\'instant';

  @override
  String get whisperSettingsKw => 'chuchotement, secret, privé, caché';

  @override
  String get whisperPickerEmpty =>
      'Personne ici ne peut recevoir de chuchotement pour l\'instant';

  @override
  String get whisperPickerError =>
      'Impossible de charger les personnes. Réessaie.';

  @override
  String get whisperChangeSemantic => 'Changer qui peut le voir';

  @override
  String whisperNamesTwo(String first, String second) {
    return '$first et $second';
  }

  @override
  String whisperNamesThree(String first, String second, String third) {
    return '$first, $second et $third';
  }

  @override
  String whisperNamesMore(int count, String first, String second) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$first, $second et $count autres',
      one: '$first, $second et 1 autre',
    );
    return '$_temp0';
  }

  @override
  String get whisperPickerCapped =>
      'Seules les 200 premières personnes sont listées. Utilise la recherche pour affiner.';

  @override
  String whisperSeenBy(int seen, int total) {
    return 'Vu par $seen sur $total';
  }

  @override
  String whisperNamesOneMore(int count, String first) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$first et $count autres',
      one: '$first et 1 autre',
    );
    return '$_temp0';
  }

  @override
  String whisperPeopleCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count personnes',
      one: '1 personne',
    );
    return '$_temp0';
  }

  @override
  String whisperBubbleHeaderTheirsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Chuchotement pour toi et $count autres',
      one: 'Chuchotement pour toi et 1 autre',
    );
    return '$_temp0';
  }

  @override
  String get whisperEveryoneLeft =>
      'Toutes les personnes à qui tu chuchotais sont parties';

  @override
  String get whisperProfileAction => 'Chuchoter';

  @override
  String get contactsTitle => 'Contacts';

  @override
  String get contactsRowSubtitle => 'Voyez qui vous connaissez déjà ici';

  @override
  String get contactsIntroTitle => 'Retrouvez vos connaissances';

  @override
  String get contactsIntroBody =>
      'Voyez lesquels de vos contacts sont sur MonkeyHub. Ils doivent aussi avoir activé cette option, et les personnes qui ont enregistré votre e-mail pourront vous trouver. Les noms et numéros restent sur cet appareil. Nous comparons des adresses e-mail brouillées et ne stockons jamais vos contacts.';

  @override
  String get contactsTurnOn => 'Activer';

  @override
  String get contactsTurnOff => 'Désactiver la synchronisation';

  @override
  String get contactsTurnOffFooter =>
      'Désactive l\'option sur tous vos appareils. Plus personne ne pourra vous trouver par e-mail.';

  @override
  String get contactsDeniedTitle => 'MonkeyHub ne peut pas voir vos contacts';

  @override
  String get contactsDeniedBody =>
      'Autorisez les contacts pour MonkeyHub dans les réglages, puis revenez ici.';

  @override
  String get contactsOpenSettings => 'Ouvrir les réglages';

  @override
  String get contactsOnMonkeyHub => 'Sur MonkeyHub';

  @override
  String get contactsNoneYet =>
      'Personne pour l\'instant. Vos contacts apparaissent dès qu\'ils activent aussi cette option, si l\'e-mail enregistré est celui de leur connexion.';

  @override
  String get contactsInviteSection => 'Inviter sur MonkeyHub';

  @override
  String get contactsInvite => 'Inviter';

  @override
  String contactsInviteMessage(String url, String username) {
    return 'Je suis sur MonkeyHub : @$username. Venez me dire bonjour : $url';
  }

  @override
  String get contactsNotFindable =>
      'Vous pouvez trouver les autres, mais eux pas encore. Pour être trouvé, associez Google ou Apple avec l\'e-mail que vos amis connaissent.';

  @override
  String get contactsSearchHint => 'Rechercher un contact';

  @override
  String get contactsFailed => 'Échec. Vérifiez votre connexion et réessayez';
}

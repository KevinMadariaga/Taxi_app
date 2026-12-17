import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/utils/result.dart';

/// Chat del usuario con soporte; el administrador responde por aquí.
abstract class SupportChatRepository {
  /// Del más viejo al más nuevo, en vivo. Los de soporte llevan `senderId`
  /// vacío.
  Stream<List<ChatMessage>> watch(String userId);

  /// Desde cuándo mostrar mensajes; `null` = todos.
  Future<Result<DateTime?>> conversationStart(String userId);

  /// Empieza otra conversación sin borrar la anterior, que soporte conserva.
  Future<Result<DateTime?>> restart(String userId);

  /// Sin red no termina hasta que vuelva.
  Future<Result<void>> send({
    required String userId,
    required String userName,
    required bool isDriver,
    required String text,
  });

  /// Con el chat a la vista no se avisa de lo que se está leyendo.
  void opened(String userId);
  void closed();

  /// Avisa en el teléfono cuando soporte responde, con la app abierta. Lo usa
  /// cada inicio mientras está montado.
  void watchReplies(String userId);
  void stopWatchingReplies();

  // ── Lado de soporte (administrador) ──

  /// La más reciente primero, en vivo.
  Stream<List<SupportChatSummary>> watchConversations();

  /// Sin esperar: lo llama al abrir la conversación.
  void markReadBySupport(String userId);

  Future<Result<void>> reply({required String userId, required String text});
}

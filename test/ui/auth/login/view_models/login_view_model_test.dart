import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/ui/auth/login/view_models/login_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../../testing/fakes/fake_session_repository.dart';
import '../../../../../testing/fakes/fake_user_repository.dart';

void main() {
  late FakeAuthRepository auth;
  late LoginViewModel vm;

  setUp(() {
    auth = FakeAuthRepository();
    vm = LoginViewModel(
      signInUseCase: SignInUseCase(
        auth: auth,
        users: FakeUserRepository(),
        session: FakeSessionRepository(),
      ),
    );
  });

  test('login correcto: deja el destino y no muestra error', () async {
    await vm.signIn.execute(SignInProvider.google);

    final result = (vm.signIn.result as Ok<AuthFlowResult>).value;
    expect(result.destination, AuthDestination.completeProfile);
    expect(vm.errorMessage, isNull);
    expect(vm.activeProvider, isNull);
  });

  test('mientras corre: indica qué botón muestra la carga', () async {
    final pending = vm.signIn.execute(SignInProvider.apple);
    expect(vm.signIn.running, isTrue);
    expect(vm.activeProvider, SignInProvider.apple);
    await pending;
  });

  test('cancelar no se muestra como error', () async {
    auth.signInResult = const Result.error(AuthCancelledException('google'));
    await vm.signIn.execute(SignInProvider.google);
    expect(vm.signIn.error, isTrue);
    expect(vm.errorMessage, isNull);
  });

  test(
    'error conocido muestra su mensaje; uno desconocido, el genérico',
    () async {
      auth.signInResult = const Result.error(NoConnectionException());
      await vm.signIn.execute(SignInProvider.google);
      expect(vm.errorMessage, const NoConnectionException().message);

      auth.signInResult = Result.error(Exception('crudo'));
      await vm.signIn.execute(SignInProvider.google);
      expect(vm.errorMessage, isNot(contains('crudo')));
    },
  );
}

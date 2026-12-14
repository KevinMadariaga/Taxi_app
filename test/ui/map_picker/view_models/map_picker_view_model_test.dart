import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/map_picker/view_models/map_picker_view_model.dart';

import '../../../../testing/fakes/fake_location_repository.dart';

void main() {
  const start = Coordinates(8.24, -73.35);

  test('con dirección inicial no la vuelve a buscar', () {
    final repo = FakeLocationRepository(address: 'Otra');
    final vm = MapPickerViewModel(
      location: repo,
      initial: start,
      initialAddress: 'Parque Principal',
    );
    addTearDown(vm.dispose);
    expect(vm.address, 'Parque Principal');
    expect(vm.isResolving, isFalse);
  });

  test('al quedarse quieto el mapa busca la dirección del centro', () {
    fakeAsync((async) {
      final repo = FakeLocationRepository(address: 'Calle 10');
      final vm = MapPickerViewModel(location: repo, initial: start);
      async.flushMicrotasks();
      expect(vm.address, 'Calle 10');

      repo.address = 'Carrera 7';
      vm.onCameraMove(const Coordinates(8.25, -73.36));
      vm.onCameraIdle();
      async.elapse(MapPickerViewModel.idleDelay);
      async.flushMicrotasks();

      final pick = vm.confirm();
      expect(pick.position, const Coordinates(8.25, -73.36));
      expect(pick.address, 'Carrera 7');
      vm.dispose();
    });
  });

  test('un movimiento mínimo no repite la búsqueda', () {
    fakeAsync((async) {
      final repo = FakeLocationRepository(address: 'Calle 10');
      final vm = MapPickerViewModel(location: repo, initial: start);
      async.flushMicrotasks();

      repo.address = 'No debería';
      vm.onCameraMove(const Coordinates(8.24001, -73.35001));
      vm.onCameraIdle();
      async.elapse(MapPickerViewModel.idleDelay);
      async.flushMicrotasks();

      expect(vm.address, 'Calle 10');
      vm.dispose();
    });
  });
}

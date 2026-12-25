import { describe, it } from 'bun:test';
import should from 'should';
import { DoctorController } from '../../src/adapters/kv/api/doctor-controller';
import { EXIT_ERROR, EXIT_OK } from '../../src/adapters/cli/exit-codes';
import { DoctorService } from '../../src/lib/kv/doctor-service';
import { FakeKeyValueStore, FakeShell, captureIo, captureSpinner } from '../helpers/fakes';

describe('DoctorController', () => {
  describe('handle', () => {
    it('should report the platform and a reachable backend with exit 0', async () => {
      // Arrange
      const store = new FakeKeyValueStore();
      const io = captureIo();
      const spinner = captureSpinner();
      const subject = new DoctorController(new DoctorService(store, new FakeShell('Darwin 25.0.0 arm64')), io, spinner);

      // Act
      const actual = await subject.handle();

      // Assert
      actual.should.equal(EXIT_OK);
      should(io.successes[0]).not.be.undefined();
      (io.successes[0] as string).should.equal('platform: Darwin 25.0.0 arm64');
      should(spinner.events.at(-1)).not.be.undefined();
      (spinner.events.at(-1) as string).should.equal('succeed:key-value backend reachable');
    });

    it('should fail the spinner and return exit 1 when the backend is unreachable', async () => {
      // Arrange
      const store = new FakeKeyValueStore({}, new Error('connection refused'));
      const io = captureIo();
      const spinner = captureSpinner();
      const subject = new DoctorController(new DoctorService(store, new FakeShell('Linux')), io, spinner);

      // Act
      const actual = await subject.handle();

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(spinner.events.at(-1)).not.be.undefined();
      (spinner.events.at(-1) as string).should.containEql('fail:key-value backend unreachable');
    });

    it('should degrade to a warning and still return exit 0 when the shell fails', async () => {
      // Arrange
      const store = new FakeKeyValueStore();
      const io = captureIo();
      const spinner = captureSpinner();
      const subject = new DoctorController(
        new DoctorService(store, new FakeShell(new Error('uname not found'))),
        io,
        spinner,
      );

      // Act
      const actual = await subject.handle();

      // Assert
      actual.should.equal(EXIT_OK);
      should(io.warnings[0]).not.be.undefined();
      (io.warnings[0] as string).should.containEql('could not detect platform');
      io.successes.should.be.empty();
    });

    it('should fail the spinner and return exit 1 when the backend answers with an unexpected value', async () => {
      // Arrange
      const store = Object.assign(new FakeKeyValueStore(), {
        get: async (): Promise<string | null> => 'something else',
      });| null> => 'something else' });
      const io = captureIo();
      const spinner = captureSpinner();
      const subject = new DoctorController(new DoctorService(store, new FakeShell('Linux')), io, spinner);

      // Act
      const actual = await subject.handle();

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(spinner.events.at(-1)).not.be.undefined();
      (spinner.events.at(-1) as string).should.equal('fail:key-value backend returned an unexpected value');
    });
  });
});

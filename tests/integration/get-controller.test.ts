import { describe, it } from 'bun:test';
import should from 'should';
import { GetController } from '../../src/adapters/kv/api/get-controller';
import { EXIT_ERROR, EXIT_OK } from '../../src/adapters/cli/exit-codes';
import { KvService } from '../../src/lib/kv/service';
import { FakeKeyValueStore, FakePrompt, captureIo } from '../helpers/fakes';

describe('GetController', () => {
  describe('handle', () => {
    it('should print the stored value and return exit 0 when the key is found', async () => {
      // Arrange
      const expected = 'hello';
      const store = new FakeKeyValueStore({ 'ns:key': expected });
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('unused'), false);

      // Act
      const actual = await subject.handle('ns', 'key');

      // Assert
      actual.should.equal(EXIT_OK);
      should(io.successes[0]).not.be.undefined();
      (io.successes[0] as string).should.equal(expected);
      io.errors.should.be.empty();
    });

    it('should warn and return exit 1 when the key is missing', async () => {
      // Arrange
      const store = new FakeKeyValueStore();
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('unused'), false);

      // Act
      const actual = await subject.handle('ns', 'key');

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(io.warnings[0]).not.be.undefined();
      (io.warnings[0] as string).should.containEql('not found: ns:key');
    });

    it('should fail fast with a missing-argument error when the key is omitted non-interactively', async () => {
      // Arrange
      const store = new FakeKeyValueStore({ 'ns:key': 'hello' });
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('key'), false);

      // Act
      const actual = await subject.handle('ns');

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(io.errors[0]).not.be.undefined();
      (io.errors[0] as string).should.containEql('missing argument: key');
      store.getCalls.should.be.empty();
    });

    it('should prompt for the key and return its value when omitted interactively', async () => {
      // Arrange
      const expected = 'hello';
      const store = new FakeKeyValueStore({ 'ns:prompted-key': expected });
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('Prompted Key'), true);

      // Act
      const actual = await subject.handle('ns');

      // Assert
      actual.should.equal(EXIT_OK);
      store.getCalls.should.deepEqual(['ns:prompted-key']);
      should(io.successes[0]).not.be.undefined();
      (io.successes[0] as string).should.equal(expected);
    });

    it('should report an unreachable backend with exit 1 when the store fails', async () => {
      // Arrange
      const store = new FakeKeyValueStore({}, new Error('connect ECONNREFUSED 127.0.0.1:6379'));
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('unused'), false);

      // Act
      const actual = await subject.handle('ns', 'key');

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(io.errors[0]).not.be.undefined();
      (io.errors[0] as string).should.containEql('failed to reach key-value backend');
    });

    it('should report invalid input with exit 1 for an empty namespace', async () => {
      // Arrange
      const store = new FakeKeyValueStore();
      const io = captureIo();
      const subject = new GetController(new KvService(store), io, new FakePrompt('unused'), false);

      // Act
      const actual = await subject.handle('!!!', 'key');

      // Assert
      actual.should.equal(EXIT_ERROR);
      should(io.errors[0]).not.be.undefined();
      (io.errors[0] as string).should.equal('invalid input: namespace must not be empty');
      store.getCalls.should.be.empty();
    });
  });
});

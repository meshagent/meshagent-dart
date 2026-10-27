import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:meshagent/meshagent.dart';
import 'package:test/test.dart';

void main() {
  test('participant mint serializes expiry with both scope and serialized grants', () async {
    final requests = <Map<String, dynamic>>[];
    final client = Meshagent(
      baseUrl: 'https://api.example.test',
      token: 'interactive',
      client: MockClient((request) async {
        requests.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response('{"token":"minted"}', 200);
      }),
    );
    expect(
      await client.mintParticipantToken(
        'p',
        name: 'worker',
        roomName: 'r',
        api: {
          'llm': {
            'models': ['openai/whisper-1'],
          },
        },
        expiresInSeconds: 3600,
      ),
      'minted',
    );
    await client.mintParticipantToken(
      'p',
      name: 'worker',
      grants: [
        {'name': 'room', 'scope': 'r'},
      ],
      expiresInSeconds: 60,
    );
    await client.mintParticipantToken('p', name: 'legacy', roomName: 'r');
    expect(requests[0]['expires_in_seconds'], 3600);
    expect(requests[0]['api'], {
      'llm': {
        'models': ['openai/whisper-1'],
      },
    });
    expect(requests[1], {
      'name': 'worker',
      'grants': [
        {'name': 'room', 'scope': 'r'},
      ],
      'expires_in_seconds': 60,
    });
    expect(requests[2], {'name': 'legacy', 'room_name': 'r'});
  });
}

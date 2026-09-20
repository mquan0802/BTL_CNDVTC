import { Controller, Get, INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { DocumentBuilder, OpenAPIObject, SwaggerModule } from '@nestjs/swagger';
import { GroupsController } from '../../modules/groups/groups.controller';
import { GroupsService } from '../../modules/groups/groups.service';
import { UploadController } from '../../modules/upload/upload.controller';
import { UsersController } from '../../modules/users/users.controller';
import { UsersService } from '../../modules/users/users.service';
import { CloudinaryService } from '../cloudinary/cloudinary.service';
import { SwaggerDoc } from './swagger-doc.util';

jest.mock('../../modules/auth/guards/jwt-auth.guard', () => ({
  JwtAuthGuard: class {},
  JwtRefreshGuard: class {}
}));

@Controller('items')
class SwaggerParamTestController {
  @Get(':id')
  @SwaggerDoc({
    summary: 'Get item',
    params: [
      {
        name: 'id',
        description: 'Item ID',
        type: 'string',
        format: 'uuid',
        example: '11111111-1111-4111-8111-111111111111'
      }
    ]
  })
  getItem(): void {}
}

describe('SwaggerDoc', () => {
  let app: INestApplication;
  let document: OpenAPIObject;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ controllers: [SwaggerParamTestController] }).compile();
    app = moduleRef.createNestApplication();
    document = SwaggerModule.createDocument(app, new DocumentBuilder().build());
  });

  afterAll(async () => {
    await app.close();
  });

  it('documents required URL parameters', () => {
    expect(document.paths['/items/{id}']?.get?.parameters).toEqual([
      {
        name: 'id',
        in: 'path',
        required: true,
        description: 'Item ID',
        schema: {
          type: 'string',
          format: 'uuid',
          example: '11111111-1111-4111-8111-111111111111'
        }
      }
    ]);
  });
});

describe('controller URL parameters', () => {
  let app: INestApplication;
  let document: OpenAPIObject;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      controllers: [GroupsController, UsersController, UploadController],
      providers: [
        { provide: GroupsService, useValue: {} },
        { provide: UsersService, useValue: {} },
        { provide: CloudinaryService, useValue: {} }
      ]
    }).compile();
    app = moduleRef.createNestApplication();
    document = SwaggerModule.createDocument(app, new DocumentBuilder().build());
  });

  afterAll(async () => {
    await app.close();
  });

  function expectPathParam(parameters: unknown, name: string): void {
    expect(parameters).toEqual(expect.arrayContaining([expect.objectContaining({ name, in: 'path', required: true })]));
  }

  it('documents all controller URL parameters', () => {
    expectPathParam(document.paths['/groups/{id}']?.get?.parameters, 'id');
    expectPathParam(document.paths['/groups/{id}']?.patch?.parameters, 'id');
    expectPathParam(document.paths['/groups/{id}/members']?.post?.parameters, 'id');
    expectPathParam(document.paths['/groups/{id}/members/{memberId}']?.delete?.parameters, 'id');
    expectPathParam(document.paths['/groups/{id}/members/{memberId}']?.delete?.parameters, 'memberId');
    expectPathParam(document.paths['/groups/{id}/archive']?.post?.parameters, 'id');
    expectPathParam(document.paths['/groups/{id}/unarchive']?.post?.parameters, 'id');
    expectPathParam(document.paths['/users/{id}']?.get?.parameters, 'id');
    expectPathParam(document.paths['/upload/image/{publicId}']?.delete?.parameters, 'publicId');
  });
});

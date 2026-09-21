import { applyDecorators, Type } from '@nestjs/common';
import { ApiBody, ApiOperation, ApiParam, ApiParamOptions, ApiResponse } from '@nestjs/swagger';

interface SwaggerDocOptions {
  summary: string;
  description?: string;
  bodyType?: Type<unknown>;
  responseType?: Type<unknown>;
  status?: number;
  isArray?: boolean;
  params?: ApiParamOptions[];
}

export function SwaggerDoc(options: SwaggerDocOptions): MethodDecorator {
  return applyDecorators(
    ApiOperation({
      summary: options.summary,
      description: options.description
    }),
    ...(options.params?.map((param) => ApiParam({ ...param, required: true })) ?? []),
    ...(options.bodyType ? [ApiBody({ type: options.bodyType, isArray: options.isArray })] : []),
    ...(options.responseType
      ? [
          ApiResponse({
            status: options.status ?? 200,
            type: options.responseType
          })
        ]
      : [])
  );
}
